#!/usr/bin/env ruby
# frozen_string_literal: true

# Recipe 04 — Ephemeral CI runner.
#
# Replace your GitHub Actions runner for a particular job with a fresh
# boxd VM forked from a golden that already has your build toolchain
# installed. The fork inherits the warm Bundler/Cargo/Yarn cache.
#
# Use case: PR runs that need full system access (Docker, sudo, kernel
# modules) without trusting them with shared runner state.

require "boxd"
require "json"

GOLDEN = ENV.fetch("BOXD_GOLDEN_CI", "ci-golden")
REPO   = ENV.fetch("GH_REPO", "chad/phoenix")
BRANCH = ENV.fetch("GH_BRANCH", "main")
SHA    = ENV.fetch("GH_SHA",    BRANCH)

compute = Boxd::Compute.new

compute.boxes.ephemeral(fork: GOLDEN, name: "ci-#{SHA[0, 7]}-#{Time.now.to_i}") do |box|
  puts "runner up at #{box.url}"

  # gh + git already auth'd on the golden — `dev-attach`-style setup.
  box.exec!(["bash", "-lc", <<~SH], env: { "REPO" => REPO, "SHA" => SHA })
    set -e
    cd ~/work || git clone "https://github.com/$REPO" work && cd ~/work
    git fetch --depth=1 origin "$SHA"
    git checkout FETCH_HEAD
  SH

  # Run whatever the project says is "test".
  result = box.exec(["bash", "-lc", "cd ~/work && (./script/test || bundle exec rake)"]) do |stream, line|
    $stdout.write("[#{stream}] #{line}")
  end

  summary = {
    ok:       result[:exit_code].zero?,
    exit:     result[:exit_code],
    box_url:  box.url,
    commit:   SHA,
  }
  File.write("ci-result.json", JSON.pretty_generate(summary))
  exit(result[:exit_code])
end
