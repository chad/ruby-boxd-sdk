# frozen_string_literal: true

require "uri"
require "shellwords"
require "open3"
require "json"

module Boxd
  # Implements the `boxd-dev` command. Given a repo reference, ensures a
  # dev VM exists for it (forked from a golden), the repo is cloned and
  # set up, a persistent tmux session is running, then drops you into it
  # over SSH.
  #
  # Repo references accepted:
  #   chad/phoenix                                  # GitHub (by convention)
  #   github.com/chad/phoenix
  #   https://github.com/chad/phoenix(.git)?
  #   git@github.com:chad/phoenix.git
  #   https://gitlab.com/group/proj
  #   <bare VM name>                                # connect to existing
  class DevCommand
    GOLDEN_DEFAULT = "dev-golden"
    BOOTSTRAP_LOCAL = File.expand_path("dev_bootstrap.sh", __dir__)
    BOOTSTRAP_REMOTE = "/tmp/dev-bootstrap"

    def initialize(argv)
      @argv = argv
    end

    def run
      do_run
    rescue Boxd::CLIMissingError => e
      warn e.message
      exit 1
    rescue Boxd::AuthenticationError
      warn <<~MSG
        boxd-dev: you're not logged in to boxd yet.

          Run:  boxd login

        (or set BOXD_TOKEN to a long-lived API key from `boxd keys create`)
      MSG
      exit 1
    rescue Boxd::Error => e
      warn "boxd-dev: #{e.message}"
      exit 1
    end

    private

    def do_run
      arg = @argv.first || ENV["BOXD_DEV_VM"] || "dev-chad"
      repo = parse_repo(arg)
      vm   = repo ? "dev-#{repo[:slug]}" : arg
      golden = ENV.fetch("BOXD_GOLDEN", GOLDEN_DEFAULT)

      preflight_repo!(repo) if repo

      compute = Boxd::Compute.new
      box     = ensure_vm(compute, vm, golden, repo)
      prep_tmux(box, repo)
      exec_attach(box)
    end

    # ---- repo reference parsing ------------------------------------------

    def parse_repo(arg)
      case arg
      when %r{\A([\w.-]+)/([\w.-]+)\z}
        github("github.com", $1, $2)
      when %r{\Ahttps?://([\w.-]+\.\w+)/([\w.-]+)/([\w.-]+?)(?:\.git)?/?\z}
        github($1, $2, $3)
      when %r{\Agit@([\w.-]+):([\w.-]+)/([\w.-]+?)(?:\.git)?\z}
        github($1, $2, $3)
      when %r{\A([\w.-]+\.\w+)/([\w.-]+)/([\w.-]+?)(?:\.git)?\z}
        github($1, $2, $3)
      end
    end

    def github(host, owner, repo)
      slug = repo.downcase.gsub(/[^a-z0-9-]+/, "-").gsub(/-+/, "-").sub(/\A-/, "").sub(/-\z/, "")
      {
        host: host,
        owner: owner,
        repo: repo,
        slug: slug,
        display: "#{owner}/#{repo}",
        clone_url: "https://#{host}/#{owner}/#{repo}.git",
      }
    end

    # ---- preflight: refuse to fork on a bad repo -------------------------

    def preflight_repo!(repo)
      return unless repo[:host] == "github.com"

      unless system("command -v gh > /dev/null 2>&1")
        warn "boxd-dev: gh CLI not installed; skipping repo preflight check."
        warn "  install for better errors: brew install gh && gh auth login"
        return
      end

      unless system("gh auth status > /dev/null 2>&1")
        warn "boxd-dev: gh not authenticated; skipping repo preflight check."
        warn "  authenticate for better errors: gh auth login"
        return
      end

      return if system("gh repo view #{Shellwords.escape(repo[:display])} > /dev/null 2>&1")

      warn "boxd-dev: #{repo[:display]} not found or inaccessible to your gh account"
      exit 1
    end

    # ---- VM lifecycle ----------------------------------------------------

    def ensure_vm(compute, vm, golden, repo)
      existing = compute.boxes.find(vm)
      if existing
        existing.resume if existing.suspended?
        return existing
      end

      unless repo
        warn "boxd-dev: no VM named '#{vm}'"
        exit 1
      end

      unless compute.boxes.find(golden)
        warn "boxd-dev: golden VM '#{golden}' doesn't exist yet — creating it..."
        compute.boxes.create(name: golden, auto_suspend_timeout: 0)
        warn "boxd-dev: created #{golden} (vanilla VM; bake setup into it later if you want)."
      end

      warn "boxd-dev: forking #{golden} → #{vm} (#{repo[:display]})..."
      compute.boxes.fork(golden, name: vm, auto_suspend_timeout: 0)
    end

    # ---- tmux + bootstrap ------------------------------------------------

    # Ensure the persistent tmux session "dev" exists on the box. If a
    # repo arg was given and the clone isn't there yet, upload the bundled
    # bootstrap script and kick it off inside pane 0 — the attaching shell
    # shows the build live and lands at a shell in the repo dir.
    def prep_tmux(box, repo)
      # Upload the gem's bootstrap script on every run so it always tracks the
      # gem version (cheap idempotent write).
      box.write_file(BOOTSTRAP_REMOTE, File.read(BOOTSTRAP_LOCAL))
      box.exec(["chmod", "+x", BOOTSTRAP_REMOTE])

      script = +<<~SH
        set -e
        if ! tmux has-session -t dev 2>/dev/null; then
          tmux new-session -d -s dev
      SH

      if repo
        script << <<~SH
          if [ ! -d "$HOME/#{repo[:repo]}" ]; then
            tmux send-keys -t dev "REPO_URL='#{repo[:clone_url]}' REPO_NAME='#{repo[:repo]}' #{BOOTSTRAP_REMOTE} && cd ~/#{repo[:repo]}" Enter
          else
            tmux send-keys -t dev "cd ~/#{repo[:repo]}" Enter
          fi
        SH
      end

      script << "        fi\n"

      box.exec(["bash", "-c", script])
    end

    # ---- final SSH attach ------------------------------------------------

    def exec_attach(box)
      ssh_host = URI(box.url).host
      exec("ssh", "-t", ssh_host, "--", "tmux new-session -A -s dev")
    end
  end
end
