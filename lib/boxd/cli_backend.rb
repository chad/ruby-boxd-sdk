# frozen_string_literal: true

require "json"
require "open3"
require "shellwords"
require "tempfile"

module Boxd
  # CLIBackend shells out to the `boxd` CLI for every operation. v0 of this
  # gem is built on this; v1 will speak gRPC directly. The public API does
  # not change between the two — only this file does.
  class CLIBackend
    DEFAULT_BIN = "boxd"

    attr_reader :bin, :env

    def initialize(api_key: nil, bin: nil, environment: nil)
      @bin = bin || ENV["BOXD_BIN"] || DEFAULT_BIN
      @env = {}
      @env["BOXD_TOKEN"]       = api_key     if api_key
      @env["BOXD_ENVIRONMENT"] = environment if environment

      assert_cli_present!
    end

    # Run `boxd <args>` and parse `--json` output. Raises on non-zero exit
    # with a typed Boxd::Error subclass when we recognise the failure.
    def call_json(*args)
      out, err, status = Open3.capture3(env, bin, "--json", *args.map(&:to_s))
      unless status.success?
        raise classify_error(err.empty? ? out : err, args)
      end

      return nil if out.strip.empty?

      JSON.parse(out, symbolize_names: true)
    rescue JSON::ParserError => e
      raise InternalError, "boxd CLI returned non-JSON output for `#{args.join(' ')}`: #{e.message}\n#{out}"
    end

    # Run `boxd <args>` and return [stdout, stderr] as strings. Used for
    # commands without --json support.
    def call_raw(*args)
      out, err, status = Open3.capture3(env, bin, *args.map(&:to_s))
      raise classify_error(err.empty? ? out : err, args) unless status.success?

      [out, err]
    end

    # Stream `boxd exec` for a single command, yielding chunks. Returns
    # the exit code captured from CLI exit status.
    #
    # The CLI does not stream stdout/stderr separately by default; we
    # capture both via pipes and yield each line as it arrives, tagging
    # the stream.
    def exec_stream(vm, cmd, env: nil, tty: false, &block)
      cli_args = ["exec"]
      cli_args << "--tty" if tty
      Array(env).each do |k, v|
        cli_args.push("-e", "#{k}=#{v}")
      end
      cli_args << vm.to_s
      cli_args << "--"
      cli_args.concat(Array(cmd).map(&:to_s))

      stdout_buf = +""
      stderr_buf = +""
      exit_code  = nil

      Open3.popen3(self.env, bin, *cli_args) do |_stdin, stdout, stderr, wait_thr|
        threads = []
        threads << Thread.new do
          stdout.each_line do |line|
            stdout_buf << line
            block&.call(:stdout, line)
          end
        end
        threads << Thread.new do
          stderr.each_line do |line|
            stderr_buf << line
            block&.call(:stderr, line)
          end
        end
        threads.each(&:join)
        exit_code = wait_thr.value.exitstatus
      end

      { stdout: stdout_buf, stderr: stderr_buf, exit_code: exit_code }
    end

    private

    def assert_cli_present!
      return if system("which #{Shellwords.escape(@bin)} > /dev/null 2>&1")

      raise CLIMissingError, <<~MSG
        boxd CLI not found on PATH (looked for `#{@bin}`).
        Install it: curl -fsSL https://boxd.sh/install.sh | sh
      MSG
    end

    def classify_error(message, args)
      msg = message.to_s
      case msg
      when /InvalidToken|unauthenticated/i
        AuthenticationError.new("boxd auth failed: #{msg}")
      when /not found/i
        NotFoundError.new("boxd #{args.first}: #{msg}")
      when /quota|limit/i
        QuotaExceededError.new(msg)
      when /timeout/i
        TimeoutError.new(msg)
      when /connection|network/i
        ConnectionError.new(msg)
      else
        Error.new("boxd #{args.join(' ')}: #{msg.strip}")
      end
    end
  end
end
