lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "boxd/version"

Gem::Specification.new do |spec|
  spec.name          = "boxd"
  spec.version       = Boxd::VERSION
  spec.authors       = ["boxd contributors"]
  spec.email         = ["hello@boxd.sh"]

  spec.summary       = "Ruby SDK for boxd.sh — forkable KVM microVMs"
  spec.description   = <<~DESC
    Idiomatic Ruby client for boxd.sh. Fork a running VM with full state in
    ~160ms, suspend and resume in sub-ms, run anything inside it, get an
    HTTPS URL at name.boxd.sh.

    v0 wraps the `boxd` CLI; v1 will speak gRPC natively. The public API
    is stable across that change.
  DESC
  spec.homepage      = "https://boxd.sh"
  spec.license       = "MIT"

  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata = {
    "homepage_uri"      => "https://boxd.sh",
    "documentation_uri" => "https://docs.boxd.sh",
    "source_code_uri"   => "https://github.com/boxd-sh/boxd-ruby",
    "bug_tracker_uri"   => "https://github.com/boxd-sh/boxd-ruby/issues",
    "changelog_uri"     => "https://github.com/boxd-sh/boxd-ruby/blob/main/CHANGELOG.md",
  }

  spec.files = Dir[
    "lib/**/*.rb",
    "lib/boxd/dev_bootstrap.sh",
    "bin/boxd-dev",
    "README.md",
    "LICENSE",
    "CHANGELOG.md",
    "boxd.gemspec",
  ]
  spec.bindir       = "bin"
  spec.executables  = ["boxd-dev"]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rake", "~> 13.0"
end
