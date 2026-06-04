# frozen_string_literal: true

require "tempfile"

module Boxd
  # A Box is the handle to a single VM. Instances are returned from
  # Compute#boxes operations; you don't construct them directly.
  class Box
    attr_reader :name, :vm_id, :url, :status, :image

    def initialize(attrs, backend:)
      @backend = backend
      refresh_from(attrs)
    end

    # Fetch the latest state from the API and update this Box in place.
    def refresh!
      refresh_from(@backend.call_json("info", @name))
      self
    end

    # Convenience: hash representation of the current cached state.
    def to_h
      {
        name: @name,
        vm_id: @vm_id,
        url: @url,
        status: @status,
        image: @image,
      }
    end

    def running?
      status == "running"
    end

    def suspended?
      %w[hibernated standby paused].include?(status)
    end

    # Run a command inside the VM.
    #
    #   box.exec(["ls", "-la"])                            # sync, blocking
    #   box.exec(["sleep", "3"], timeout: 1)               # raises TimeoutError
    #   box.exec(["bash", "-lc", "for i in 1 2 3; ...]) do |stream, chunk|
    #     # stream is :stdout or :stderr
    #   end
    #
    # Returns Hash {stdout:, stderr:, exit_code:}. Raises ExecError if
    # `raise_on_error: true` and exit_code != 0.
    def exec(cmd, env: nil, tty: false, timeout: nil, raise_on_error: false, &block)
      result =
        if timeout
          run_with_timeout(timeout) { @backend.exec_stream(@name, cmd, env: env, tty: tty, &block) }
        else
          @backend.exec_stream(@name, cmd, env: env, tty: tty, &block)
        end

      if raise_on_error && result[:exit_code] != 0
        raise ExecError.new(
          "exec exited #{result[:exit_code]}: #{result[:stderr].strip.lines.last}",
          **result,
        )
      end
      result
    end

    # Run a command and return stdout as a String, raising on any non-zero
    # exit. Convenience for one-liners.
    def exec!(cmd, **opts)
      r = exec(cmd, **opts, raise_on_error: true)
      r[:stdout]
    end

    # Write content to a path inside the VM.
    #
    #   box.write_file("/tmp/hello.txt", "hello world")
    #   box.write_file("/etc/conf",      File.read("./conf"))
    #   box.write_file("/tmp/blob",      io_object)         # responds to :read
    def write_file(path, content)
      data =
        if content.respond_to?(:read)
          content.read
        else
          content.to_s
        end

      Tempfile.create(["boxd-write", File.extname(path)]) do |tmp|
        tmp.binmode
        tmp.write(data)
        tmp.flush
        @backend.call_raw("cp", tmp.path, "#{@name}:#{path}")
      end
      path
    end

    # Copy a file FROM the VM to the local filesystem. Returns the local path.
    def read_file(remote_path, local_path = nil)
      local_path ||= Tempfile.new(File.basename(remote_path)).path
      @backend.call_raw("cp", "#{@name}:#{remote_path}", local_path)
      local_path
    end

    def suspend
      @backend.call_raw("pause", @name)
      refresh!
    end
    alias pause suspend

    def resume
      @backend.call_raw("resume", @name)
      refresh!
    end

    def reboot
      @backend.call_raw("reboot", @name)
      refresh!
    end

    def destroy
      @backend.call_raw("destroy", @name, "--confirm")
      @status = "destroyed"
      self
    end

    # Wait until status matches `target` (String or Array). Polls `info`.
    # Returns self on match; raises TimeoutError after `timeout` seconds.
    def wait_for(target, timeout: 60, interval: 1)
      targets = Array(target).map(&:to_s)
      deadline = Time.now + timeout
      until targets.include?(refresh!.status)
        raise TimeoutError, "wait_for(#{targets.inspect}) timed out after #{timeout}s; status=#{status}" \
          if Time.now >= deadline
        sleep interval
      end
      self
    end

    def inspect
      "#<Boxd::Box name=#{@name.inspect} status=#{@status.inspect} url=#{@url.inspect}>"
    end

    private

    def refresh_from(attrs)
      attrs ||= {}
      @name   = attrs[:name]   || @name
      @vm_id  = attrs[:vm_id]  || @vm_id
      @status = attrs[:status] || @status
      @image  = attrs[:image]  || @image
      raw_url = attrs[:url]    || @url
      @url    = raw_url && (raw_url.start_with?("http") ? raw_url : "https://#{raw_url}")
    end

    def run_with_timeout(seconds)
      result = nil
      thread = Thread.new { result = yield }
      unless thread.join(seconds)
        thread.kill
        raise TimeoutError, "operation exceeded #{seconds}s"
      end
      result
    end
  end
end
