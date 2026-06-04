#!/usr/bin/env ruby
# frozen_string_literal: true

# Recipe 01 — Run untrusted LLM-generated code safely.
#
# The classic "code interpreter" pattern. An LLM returns a snippet of Ruby
# (or Python, or shell — we don't trust it). Fork a fresh sandbox from the
# golden, execute the code, capture stdout/stderr/exit, throw the VM away.
#
# Setup:
#   gem install boxd
#   export BOXD_API_KEY=...
#   ruby examples/01_run_untrusted_llm_code.rb

require "boxd"

GOLDEN = ENV.fetch("BOXD_GOLDEN", "dev-golden")

# Pretend this came back from your LLM call.
code = <<~RUBY
  require "json"
  numbers = (1..100).to_a.shuffle
  puts JSON.generate(sorted: numbers.sort.first(5))
RUBY

compute = Boxd::Compute.new

result = compute.boxes.ephemeral(fork: GOLDEN, name: "untrusted-#{Time.now.to_i}") do |box|
  box.write_file("/tmp/snippet.rb", code)
  box.exec(["ruby", "/tmp/snippet.rb"], timeout: 10)
end

if result[:exit_code].zero?
  puts "snippet ok: #{result[:stdout].strip}"
else
  warn "snippet failed (#{result[:exit_code]}): #{result[:stderr].strip}"
end
