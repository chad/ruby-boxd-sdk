# frozen_string_literal: true

module Boxd
  # Collection accessor for boxes. Exposed as `compute.boxes`.
  class BoxService
    def initialize(backend)
      @backend = backend
    end

    # List all boxes on the account.
    def list
      Array(@backend.call_json("list")).map { |attrs| Box.new(attrs, backend: @backend) }
    end

    # Get a single box by name. Raises NotFoundError if missing.
    def get(name)
      Box.new(@backend.call_json("info", name), backend: @backend)
    end

    # Like #get, but returns nil if the box doesn't exist.
    def find(name)
      get(name)
    rescue NotFoundError
      nil
    end

    # Create a fresh box.
    #
    #   compute.boxes.create(name: "my-box", auto_suspend_timeout: 0)
    def create(name: nil, auto_suspend_timeout: nil, restart: nil)
      args = ["new"]
      args.push("--name", name) if name
      args.push("--auto-suspend-timeout", auto_suspend_timeout.to_s) if auto_suspend_timeout
      args.push("--restart", restart.to_s) if restart
      Box.new(@backend.call_json(*args), backend: @backend)
    end

    # Fork an existing box. `source` is the source box's name or ID.
    #
    #   compute.boxes.fork("dev-golden", name: "preview-pr-42")
    def fork(source, name: nil, auto_suspend_timeout: nil)
      args = ["fork", source.to_s]
      args.push("--name", name) if name
      args.push("--auto-suspend-timeout", auto_suspend_timeout.to_s) if auto_suspend_timeout
      Box.new(@backend.call_json(*args), backend: @backend)
    end

    # Fork-or-get: if `name` already exists, return that box; otherwise fork
    # from `source`. Handy for idempotent provisioning.
    def fork_or_get(source, name:, **opts)
      existing = find(name)
      return existing if existing

      fork(source, name: name, **opts)
    end

    # Ephemeral: fork a source box, yield it, and destroy when the block
    # exits (even on exception). Use for one-shot agent tasks where the
    # fork should disappear afterwards.
    #
    #   compute.boxes.ephemeral(fork: "dev-golden") do |box|
    #     box.exec!(["bash", "-lc", "cargo test"])
    #   end
    def ephemeral(fork: nil, create: nil, name: nil, **opts)
      box =
        if fork
          self.fork(fork, name: name, **opts)
        else
          create(name: name, **(create || {}), **opts)
        end
      yield box
    ensure
      box&.destroy if box && box.status != "destroyed"
    end
  end
end
