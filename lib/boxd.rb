# frozen_string_literal: true

# boxd — Ruby SDK for boxd.sh
#
#   require "boxd"
#
#   compute = Boxd::Compute.new(api_key: ENV["BOXD_API_KEY"])
#   box     = compute.boxes.fork("dev-golden", name: "my-fork")
#   box.exec!(["bash", "-lc", "echo hello from $(hostname)"])
#   box.suspend
#
# See README.md or examples/ for more.

require "boxd/version"
require "boxd/errors"
require "boxd/cli_backend"
require "boxd/box"
require "boxd/box_service"
require "boxd/compute"

module Boxd
end
