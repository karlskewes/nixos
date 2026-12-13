{
  config,
  lib,
  pkgs,
  isDarwin,
  isLinux,
  ...
}:
{
  imports = [ ./neovim.nix ];

  options.custom.git.signing = {
    enable = lib.mkOption {
      description = "sign git commits and tags using machine_default.pub";
      type = lib.types.bool;
      default = false;
    };
  };

  config = {
    # Let Home Manager install and manage itself.
    programs.home-manager.enable = true;
    news.display = "silent";

    # manage XDG directories
    xdg.enable = true;
    xdg.autostart.enable = true;

    #---------------------------------------------------------------------
    # Packages
    #---------------------------------------------------------------------

    home.packages =
      with pkgs;
      (lib.optionals isDarwin [ ])
      ++ (lib.optionals isLinux [
        lshw
        psmisc
        usbutils
        brightnessctl
        alsa-utils
        iptraf-ng
      ])
      ++ [
        dnsutils
        pciutils

        # abcde # abcde -a cddb,read,encode,tag,move,playlist,clean,getalbumart -d /dev/cdrom -o mp3:-b320
        # easytag # requires configuration.nix 'programs.dconf.enable = true;'
        fatsort # fat32 file on disk sorter

        fd
        file
        fswatch # fswatch path/to/file(s) | (while read fname; do echo "$fname"; <cmd> "$fname"; done)
        gron # sed'able json
        zenith # htop replacement
        jq
        libqalculate # qalc - CLI calculator
        lsof
        nixfmt
        nix-diff # nix-diff /run/current-system ./result
        nvd # nix diff tool
        rename
        renameutils # qmv - vim like bulk rename
        ripgrep
        rpl
        sshfs # android phone SimpleSSHD
        tcpdump
        tree
        unzip
        zip

        # https://nixos.wiki/wiki/Packaging/Binaries
        # file path/to/broken/file
        # ldd path/to/broken/file
        # Can patch interpreter for downloaded binary to the same interpeter used
        # by NixOS built package (which has correct interpreter set).
        # patchelf --set-interpreter $(patchelf --print-interpreter $(which cp)) path/to/broken/file
        patchelf
      ];

    #---------------------------------------------------------------------
    # Env vars and dotfiles
    #---------------------------------------------------------------------

    home.sessionVariables = {
      LANG = "en_US.UTF-8";
      LC_CTYPE = "en_US.UTF-8";
      LC_ALL = "en_US.UTF-8";
      EDITOR = "nvim";
      PAGER = "bat";
      # "less --RAW-CONTROL-CHARS --ignore-case --hilite-unread --silent --quit-if-one-screen --quit-on-intr";
      # https://github.com/sharkdp/bat?tab=readme-ov-file#man
      # TODO: fix
      # MANPAGER =
      #   "sh -c 'awk '''{ gsub(/x1B[[0-9;]*m/, \"\", $0); gsub(/.x08/, \"\", $0); print }''' | bat -p -lman'";
    };
    home.sessionPath = [
      "$HOME/.local/bin" # toolseh
      "$HOME/.cargo/bin" # rust
      "$HOME/go/bin" # golang
    ];
    home.shellAliases = {
      # Enable aliases to be evaluated when provided to the following commands (HACK trailing space):
      sudo = "sudo ";
      watch = "watch ";

      # One less char.
      v = "nvim";

      # Easier navigation: .., ..., ...., ....., ~ and -
      ".." = "cd ..";
      "..." = "cd ../..";
      "...." = "cd ../../..";
      "....." = "cd ../../../..";
      "......" = "cd ../../../../..";

      # Kitty Terminal inline image viewer kitten (plugin) icat
      icat = "kitty +kitten icat";

      # IP addresses
      pubip = "dig +short myip.opendns.com @resolver1.opendns.com";
      localip = "sudo ifconfig | grep -Eo 'inet (addr:)?([0-9]*\\.){3}[0-9]*' | grep -Eo '([0-9]*\\.){3}[0-9]*' | grep -v '127.0.0.1'";
      ips = "sudo ip add | grep -o 'inet6\\? \\(addr:\\)\\?\\s\\?\\(\\(\\([0-9]\\+\\.\\)\\{3\\}[0-9]\\+\\)\\|[a-fA-F0-9:]\\+\\)' | awk '{ sub(/inet6? (addr:)? ?/, \"\"); print }'";
    };

    #---------------------------------------------------------------------
    # Programs
    #---------------------------------------------------------------------

    home.file."kube-ps1.sh" = {
      source = ../../dotfiles/kube-ps1.sh;
    };
    programs.bash = {
      enable = true;

      initExtra = ''
        # tell ssh to use gcr instead of gpg agent. Darwin uses MacOS agent.
        # Darwin: ssh-add --apple-use-keychain /path/to/private_key
        if [ "$(uname)" != "Darwin" ]; then
          export SSH_AUTH_SOCK=/run/user/"$(id --user)"/gcr/ssh
        fi

        # Case-insensitive globbing (used in pathname expansion)
        shopt -s nocaseglob

        # Append to the Bash history file, rather than overwriting it
        shopt -s histappend

        # Autocorrect typos in path names when using `cd`
        shopt -s cdspell

        ${builtins.readFile ../../dotfiles/functions.sh}

        ${builtins.readFile ../../dotfiles/bash_prompt.sh}
      '';
    };

    programs.bat = {
      enable = true;
      config = {
        style = "plain";
        theme = "catppuccin";
        pager = "less --RAW-CONTROL-CHARS --ignore-case --hilite-unread --silent --quit-if-one-screen --quit-on-intr";
      };
      themes = {
        catppuccin = {
          src = pkgs.fetchFromGitHub {
            owner = "catppuccin";
            repo = "bat";
            rev = "6810349b28055dce54076712fc05fc68da4b8ec0";
            # sha256 = lib.fakeSha256; # use when bump rev, build and copy failed sha256.
            sha256 = "sha256-lJapSgRVENTrbmpVyn+UQabC9fpV1G1e+CdlJ090uvg=";
          };
          file = "themes/Catppuccin Mocha.tmTheme";
        };
      };
    };

    programs.broot = {
      enable = true;
      enableBashIntegration = true;
      # TODO: override up/down to match vim/etc instead of having to use arrows.
    };

    programs.delta = {
      enable = true;
      enableGitIntegration = true;
      enableJujutsuIntegration = true;
      # for theme will probably need to do this: https://github.com/catppuccin/nix
      # git -c delta.line-numbers=true show
    };

    programs.fzf = {
      enable = true;
      defaultOptions = [
        "--color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8"
        "--color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc"
        "--color=marker:#f5e0dc,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8"
      ];
      fileWidget.options = [
        "--preview 'bat --color=always --style=numbers --line-range=:500 {}'"
      ];
    };

    # Create approved git signing ssh key list.
    home.file.".ssh/allowed_signers" = lib.mkIf config.custom.git.signing.enable {
      text = ''
        ${config.programs.git.settings.user.email} namespaces="git" ${
          builtins.readFile (config.home.homeDirectory + "/.ssh/machine_default.pub")
        }
      '';
    };

    programs.jujutsu = {
      enable = true;
      settings = {
        # user = {
        #   email = "jdoe@example.org";
        #   name = "John Doe";
        # };

        # https://github.com/jj-vcs/jj/blob/v0.36.0/docs/revsets.md#string-patterns
        remotes = {
          origin = {
            auto-track-bookmarks = "main | master | karlskewes*";
            auto-track-created-bookmarks = "*";
          };
          upstream = {
            auto-track-bookmarks = "main | master | karlskewes*";
            auto-track-created-bookmarks = "*";
          };
        };

        ui = {
          # paginate = "never";
          default-command = "log"; # default, or try "status";
          # pager = "delta"; # set vai programs.delta.enableJujutsu...
        };

        # https://github.com/jj-vcs/jj/blob/main/docs/config.md#ssh-signing
        # git.sign-on-push = true; # if slow, for now sign on commit so can validate.
        signing = lib.mkIf config.custom.git.signing.enable {
          behavior = "own";
          backend = "ssh";
          key = "${config.home.homeDirectory}/.ssh/machine_default.pub";
          backends.ssh.allowed-signers = "${config.home.homeDirectory}/.ssh/allowed_signers";
        };

        aliases = {
          # fetch all remotes: origin, upstream, etc
          gf = [
            "git"
            "fetch"
          ];

          # fetch all remotes, create a new change off trunk
          gfnt = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              set -euo pipefail
              jj git fetch
              jj new 'trunk()'
            ''
            ""
          ];

          # fetch GitHub origin or upstream PR and jj new of it.
          # Does not track remote branch due to different names (branch vs bookmark).
          # Does not support pushing to branch due to different names.
          # See: https://github.com/jj-vcs/jj/discussions/5388
          gfopr = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              set -euo pipefail
              git fetch origin pull/"$1"/head:pr-"$1"
              jj new pr-"$1"
            ''
            ""
          ];
          # --force enables re-running and pulling freshest upstream PR
          gfuppr = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              set -euo pipefail
              git fetch --force upstream pull/"$1"/head:pr-"$1"
              jj new pr-"$1"
            ''
            ""
          ];

          gp = [
            "git"
            "push"
          ];
          # push auto-created new bookmark named after current change id.
          gpc = [
            "git"
            "push"
            "-c"
            "@"
          ];

          # paging log of all changes.
          # optional revset (or branch) first, optional paths after "--".
          # e.g: `jj lg`, `jj lg main`, `jj lg --flake.nix`, `jj lg main -- flake.nix`
          lg = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              rev=""
              if [ $# -gt 0 ] && [ "$1" != "--" ]; then
                rev="$1";
                shift;
              fi
              if [ "$1" = "--" ]; then shift; fi
              if [ -z "$rev" ]; then rev="@ | trunk()"; fi
              jj log -r "::($rev)" -- "$@"
            ''
            ""
          ];

          # files changed, with line counts: `jj ds` in the current change,
          # `jj dst` since trunk.
          # optional paths after "--", e.g: `jj dst -- dotfiles/`
          ds = [
            "diff"
            "--stat"
          ];
          dst = [
            "diff"
            "--from"
            "trunk()"
            "--stat"
          ];

          # rebasing - e.g: `git rebase main`, can run on feature branch/bookmark.
          # --skip-emptied to drop now-empty changes, particularly common in stacked PR's.
          rbm = [
            "rebase"
            "--skip-emptied"
            "-d"
            "main"
          ];
          rbms = [
            "rebase"
            "--skip-emptied"
            "-d"
            "master"
          ];
          rbs = [
            "rebase"
            "--skip-emptied"
          ];
          rbt = [ "retrunk" ];

          # jj retrunk --source <bookmark|change-id> # rebase bookmark on trunk() (main|master/etc)
          retrunk = [
            "rebase"
            "--skip-emptied"
            "-d"
            "trunk()"
          ];

          # jj grau $1 $2 # <branch> <repo>
          # https://docs.jj-vcs.dev/latest/guides/multiple-remotes/#contributing-upstream-with-a-github-style-fork
          grau = [
            "util"
            "exec"
            "--"
            "bash"
            "-c"
            ''
              set -euo pipefail

              # Add the remote
              jj git remote add upstream "$2"

              # Fetch from both remotes by default
              jj config set --repo git.fetch '["upstream", "origin"]'

              # Push only to the fork by default
              jj config set --repo git.push origin

              # Track both remote bookmarks
              jj bookmark track "$1"

              # The upstream repository defines the trunk
              jj config set --repo 'revset-aliases."trunk()"' "$1"@upstream

              # Show config
              jj config list --repo

              # Fetch upstream
              jj git fetch
            ''
            ""
          ];

          # https://github.com/jj-vcs/jj/discussions/5568#discussioncomment-13034102
          # move (stale) bookmark to closest change, do before running `jj git push`
          tug = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              if [ "x$1" = "x" ]; then
                jj bookmark move --from "closest_bookmark(@)" --to "closest_pushable(@)"
              else
                jj bookmark move --to "closest_pushable(@)" "$@"
              fi
            ''
            ""
          ];
        };

        revset-aliases = {
          # jj log -r "<revset-alias(<change-id>)"
          "closest_bookmark(to)" = "heads(::to & bookmarks())";
          "closest_pushable(to)" =
            ''heads(::to & mutable() & ~description(exact:"") & (~empty() | merges()))'';
        };

        template-aliases = {
          # only show unique part of change id's
          "format_short_change_id(id)" = "id.shortest()";
          # relative timestamps, e.g: "5 months ago()";
          "format_timestamp(timestamp)" = "timestamp.ago()";
        };

      };
    };

    programs.git = {
      enable = true;
      # ssh verification: `git log --show-signature`
      signing = lib.mkIf config.custom.git.signing.enable {
        signByDefault = true;
        format = "ssh";
        key = "${config.home.homeDirectory}/.ssh/machine_default.pub";

      };
      settings.gpg.ssh.allowedSignersFile = lib.mkIf config.custom.git.signing.enable "~/.ssh/allowed_signers";

      settings = {
        alias = {
          bd = ''
            !f() {
              local curbr;
              curbr=$(git rev-parse --abbrev-ref HEAD);
              if [ "$curbr" == "main" ] || [ "$curbr" == "master" ]; then
                echo "WARNING: won't delete '$curbr' branch";
              else
                git checkout main && git branch -D $curbr;
              fi;
            }; f
          '';
          co = "checkout";
          cob = "checkout -b";
          # https://github.com/junegunn/fzf/wiki/examples#git
          cof = ''
            !f() {
              local branches branch;
              branches=$(git --no-pager branch -vv);
              branch=$(echo "$branches" | fzf +m);
              git checkout $(echo "$branch" | awk '{print $1}' | sed "s/.* //");
            }; f
          '';
          com = "checkout main";
          coms = "checkout master";
          c = "commit";
          ca = "commit --amend";
          caa = "commit --amend --all";
          cf = "commit --fixup";
          cff = ''
            !f() {
              commit=$(git log \
                origin/main..HEAD \
                --abbrev-commit \
                --pretty=oneline | \
                fzf --no-multi | \
                cut -d ' ' -f1 \
              )
              if [ -z "$commit" ]; then
                echo "WARNING: no commit specified, aborting...";
              else
                git commit --fixup "$commit";
              fi
            }; f
          '';
          cm = "commit --message";
          d = "diff";
          fup = "fetch upstream";
          fuppr = "!f() { git fetch upstream pull/\${1}/head:pr-\${1}; git checkout pr-\${1}; }; f";
          fopr = "!f() { git fetch origin pull/\${1}/head:pr-\${1}; git checkout pr-\${1}; }; f";
          lg = ''
            !f() {
              git log \
              --color \
              --graph \
              --abbrev-commit \
              --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset';
            }; f
          '';
          mupm = "merge upstream/main";
          mupms = "merge upstream/master";
          pr = "pull --rebase";
          pf = "push --force-with-lease";
          rba = "rebase --abort";
          rbc = "rebase --continue";
          rbi = "rebase --interactive";
          rbim = "rebase --interactive main";
          rbims = "rebase --interactive master";
          rbm = "rebase main";
          rbms = "rebase master";
          rbupm = "rebase upstream/main";
          rbupms = "rebase upstream/master";
          raup = "remote add upstream";
          s = "status";
        };

        branch.sort = "committerdate";
        commit.verbose = "true";
        diff.algorithm = "histogram";
        diff.colorMoved = "plain";
        diff.mnemonicPrefix = "true";
        diff.renames = "true";
        fetch.prune = "true";

        init.defaultBranch = "main";
        merge.conflictstyle = "zdiff3";
        pull.rebase = "true";
        push.default = "current";
        push.autoSetupRemote = "true";
        rebase.autosquash = "true";
        rebase.autostash = "true";
        rebase.updateRefs = # sometimes not helpful but at least you can delete from commit list.
          "true"; # https://andrewlock.net/working-with-stacked-branches-in-git-is-easier-with-update-refs/
        tag.sort = "version:refname";
      };
    };

    programs.readline = {
      enable = true;
      extraConfig = ''
        # Make Tab autocomplete regardless of filename case
        set completion-ignore-case on

        # List all matches in case multiple possible completions are possible
        set show-all-if-ambiguous on

        # Immediately add a trailing slash when autocompleting symlinks to directories
        set mark-symlinked-directories on

        # Use the text that has already been typed as the prefix for searching through
        # commands (i.e. more intelligent Up/Down behavior)
        "\e[B": history-search-forward
        "\e[A": history-search-backward

        # Do not autocomplete hidden files unless the pattern explicitly begins with a dot
        set match-hidden-files off

        # Show all autocomplete results at once
        set page-completions off

        # Be more intelligent when autocompleting by also looking at the text after
        # the cursor. For example, when the current line is "cd ~/src/mozil", and
        # the cursor is on the "z", pressing Tab will not autocomplete it to "cd
        # ~/src/mozillail", but to "cd ~/src/mozilla". (This is supported by the
        # Readline used by Bash 4.)
        set skip-completed-text on
      '';
    };

    # z - jump rust replacement
    programs.zoxide = {
      enable = true;
    };

  };
}
