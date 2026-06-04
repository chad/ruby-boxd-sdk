# frozen_string_literal: true

module Boxd
  # Compute is the entry point. It holds the credentials + CLI backend
  # and exposes service accessors (currently just #boxes).
  #
  #   compute = Boxd::Compute.new(api_key: ENV["BOXD_API_KEY"])
  #   compute.boxes.list
  #   compute.whoami
  #
  # If api_key: is omitted, the boxd CLI's stored login credentials are
  # used (i.e. whatever `boxd login` set up locally).
  class Compute
    attr_reader :backend

    def initialize(api_key: nil, bin: nil, environment: nil)
      api_key   ||= Boxd.config.api_key
      environment ||= Boxd.config.environment
      @backend = CLIBackend.new(api_key: api_key, bin: bin, environment: environment)
    end

    def boxes
      @boxes ||= BoxService.new(@backend)
    end

    def whoami
      @backend.call_json("whoami")
    end
  end

  # Process-wide defaults. Useful for Rails initializers and scripts.
  #
  #   Boxd.configure do |c|
  #     c.api_key     = ENV["BOXD_API_KEY"]
  #     c.environment = "production"   # or "staging"
  #   end
  class Configuration
    attr_accessor :api_key, :environment
  end

  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield config
    end
  end
end
