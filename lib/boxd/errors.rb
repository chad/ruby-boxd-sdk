# frozen_string_literal: true

module Boxd
  class Error < StandardError; end

  class AuthenticationError < Error; end
  class NotFoundError < Error; end
  class InvalidArgumentError < Error; end
  class QuotaExceededError < Error; end
  class TimeoutError < Error; end
  class ConnectionError < Error; end
  class InternalError < Error; end
  class CLIMissingError < Error; end

  class ExecError < Error
    attr_reader :exit_code, :stdout, :stderr

    def initialize(message, exit_code:, stdout:, stderr:)
      super(message)
      @exit_code = exit_code
      @stdout = stdout
      @stderr = stderr
    end
  end
end
