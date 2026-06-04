#!/usr/bin/env ruby
# frozen_string_literal: true

# Recipe 03 — Parallel agent bake-off.
#
# Three independent agents, each in their own forked VM, race to build the
# same thing from the same prompt. You collect their URLs and pick the
# winner. Each VM ships pre-auth'd Claude Code, so we just hand it the
# prompt and go.

require "boxd"
require "thread"

GOLDEN = ENV.fetch("BOXD_GOLDEN", "dev-golden")
PROMPT = ARGV.first || "Build a minimal Pomodoro timer at /home/boxd/app/index.html"

STRATEGIES = {
  "architect" => "Plan first, build defensively, handle edge cases.",
  "designer"  => "Maximise visual polish. Heavy CSS, motion, type-driven.",
  "hacker"    => "Minimal. Bold. Unexpected. Surprise me.",
}

compute = Boxd::Compute.new
build_id = Time.now.to_i.to_s(36)[-6..]

results = Queue.new
threads = STRATEGIES.map do |name, voice|
  Thread.new do
    box = compute.boxes.fork(GOLDEN, name: "bake-#{build_id}-#{name}")
    full_prompt = "#{voice}\n\nTask: #{PROMPT}"
    box.write_file("/tmp/prompt.txt", full_prompt)
    result = box.exec(
      ["bash", "-lc", 'cd /home/boxd/app && claude -p "$(cat /tmp/prompt.txt)" ' \
                     "--dangerously-skip-permissions --output-format text"],
      timeout: 15 * 60,
    )
    box.suspend
    results << { name: name, url: box.url, ok: result[:exit_code].zero?, box: box }
  end
end
threads.each(&:join)

puts "build #{build_id} complete — compare:"
STRATEGIES.size.times do
  r = results.pop
  status = r[:ok] ? "✓" : "✗"
  puts "  #{status} #{r[:name].ljust(10)} #{r[:url]}"
end
