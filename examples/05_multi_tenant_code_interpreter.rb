#!/usr/bin/env ruby
# frozen_string_literal: true

# Recipe 05 — Multi-tenant code interpreter.
#
# Imagine you ship a hosted Jupyter-style product where every customer
# session is its own isolated Linux VM. You want:
#   - Cold-start in <1s when a customer opens a session.
#   - Persist their state across sessions.
#   - Tear nothing down — boxd auto-suspends idle VMs to ~$0.
#
# Pattern: one box per customer (named after their account), reused on
# every session. Forked from a golden the first time. Long-lived disk;
# suspended between sessions.

require "boxd"

GOLDEN = ENV.fetch("BOXD_GOLDEN", "interpreter-golden")

class InterpreterPool
  def initialize(compute, golden:)
    @compute = compute
    @golden  = golden
  end

  # Return a live, ready-to-use box for the given customer. Creates or
  # resumes as needed; idempotent across sessions.
  def session_for(customer_id)
    name = "ipy-#{customer_id}"
    box  = @compute.boxes.fork_or_get(@golden, name: name, auto_suspend_timeout: 60)
    box.resume if box.suspended?
    box
  end

  # Run a snippet for a customer; suspend the box afterwards so we stop
  # paying for it within a minute of idle.
  def run(customer_id, code)
    box = session_for(customer_id)
    box.write_file("/tmp/cell.py", code)
    result = box.exec(["python3", "/tmp/cell.py"], timeout: 60)
    # We don't suspend explicitly — auto-suspend (set above to 60s of
    # network idle) handles it for us. That's the point: pay-per-active.
    {
      session: customer_id,
      url:     box.url,
      ok:      result[:exit_code].zero?,
      out:     result[:stdout],
      err:     result[:stderr],
    }
  end
end

pool = InterpreterPool.new(Boxd::Compute.new, golden: GOLDEN)

# Demo: same customer, two sessions, see state persist.
puts pool.run("acme-001", "x = 41\nprint('cell 1 done')")
puts pool.run("acme-001", "import os\nprint('cell 2: home =', os.path.expanduser('~'))")
