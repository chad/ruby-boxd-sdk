#!/usr/bin/env ruby
# frozen_string_literal: true

# Live smoke test against a real boxd account. Forks dev-golden, runs a
# few commands, suspends, destroys. Verifies all major API surfaces.

require "boxd"

GOLDEN = ENV.fetch("BOXD_GOLDEN", "dev-golden")
NAME   = "ruby-smoke-#{Time.now.to_i.to_s(36)[-6..]}"

def ok(label)
  puts "  ✓ #{label}"
end

def fail!(label, err)
  puts "  ✗ #{label}: #{err.class}: #{err.message}"
  exit 1
end

puts "boxd ruby SDK smoke test"
compute = Boxd::Compute.new
ok "Compute.new"

# whoami
who = compute.whoami
ok "compute.whoami → user=#{who[:user] || who[:user_id] || who.inspect[0, 60]}"

# list
boxes = compute.boxes.list
ok "compute.boxes.list → #{boxes.size} boxes"

# fork
box = compute.boxes.fork(GOLDEN, name: NAME)
ok "compute.boxes.fork(#{GOLDEN}) → #{box.name} @ #{box.url}"

begin
  # exec sync
  r = box.exec(["bash", "-lc", "echo hello; whoami; hostname"])
  ok "box.exec → exit #{r[:exit_code]}, stdout='#{r[:stdout].strip.gsub("\n", ' | ')}'"

  # exec! convenience
  out = box.exec!(["uname", "-s"]).strip
  ok "box.exec! → '#{out}'"

  # env vars from /etc/environment (the dev-golden setup)
  out = box.exec!(["bash", "-lc", "echo -n \"OPENAI=${OPENAI_API_KEY:0:7}\""])
  ok "env-vars baked in → #{out}"

  # write_file + read back
  payload = "ruby-smoke @ #{Time.now}\n"
  box.write_file("/tmp/ruby-smoke.txt", payload)
  back = box.exec!(["cat", "/tmp/ruby-smoke.txt"])
  raise "round-trip failed: #{back.inspect}" unless back == payload
  ok "box.write_file → #{payload.bytesize} bytes round-trip"

  # streaming exec
  chunks = []
  box.exec(["bash", "-lc", 'for i in 1 2 3; do echo "tick $i"; done']) do |stream, line|
    chunks << "[#{stream}] #{line.chomp}"
  end
  ok "streaming exec yielded #{chunks.size} lines (first: '#{chunks.first}')"

  # raise_on_error
  begin
    box.exec(["bash", "-c", "exit 7"], raise_on_error: true)
    fail!("raise_on_error", RuntimeError.new("did not raise"))
  rescue Boxd::ExecError => e
    ok "raise_on_error raised ExecError (exit #{e.exit_code})"
  end

  # suspend / resume
  box.suspend
  ok "box.suspend → status=#{box.status}"
  box.resume
  ok "box.resume → status=#{box.status}"
ensure
  # destroy
  begin
    box.destroy
    ok "box.destroy"
  rescue StandardError => e
    fail!("box.destroy", e)
  end
end

puts "all green."
