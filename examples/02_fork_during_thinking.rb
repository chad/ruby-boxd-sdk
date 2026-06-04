#!/usr/bin/env ruby
# frozen_string_literal: true

# Recipe 02 — Fork an agent mid-thought.
#
# Your agent is mid-run inside a box (compiling, scraping, holding state in
# memory). You want to branch and try two different next steps without
# losing the warm state. With boxd, fork the running VM — both children
# inherit the full process tree, open sockets, in-memory caches.
#
# This recipe simulates: start a long-running process in a parent box,
# fork into two children, run divergent commands in each.

require "boxd"

GOLDEN = ENV.fetch("BOXD_GOLDEN", "dev-golden")
RUN_ID = Time.now.to_i.to_s(36)[-6..]

compute = Boxd::Compute.new

parent = compute.boxes.fork(GOLDEN, name: "branch-parent-#{RUN_ID}")
puts "parent forked: #{parent.url}"

# Seed in-memory state in the parent. Anything written to the running
# VM's memory is captured when we fork it.
parent.exec!(["bash", "-lc", <<~SH])
  mkdir -p /tmp/state
  echo "shared-warm-cache" > /tmp/state/cache
SH

children = %w[branch-a branch-b].map do |label|
  child = compute.boxes.fork(parent.name, name: "branch-#{label}-#{RUN_ID}")
  puts "  #{label} → #{child.url}"
  [label, child]
end

# Each child diverges. Both started with the parent's shared cache.
children.each do |label, child|
  output = child.exec!(["bash", "-lc", "cat /tmp/state/cache && echo \"diverged: #{label}\""])
  puts "[#{label}] #{output.strip.lines.last(2).join(' / ')}"
end

# Tear down. Parent + children all disposable.
[parent, *children.map(&:last)].each(&:destroy)
