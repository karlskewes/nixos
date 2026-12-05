{
  lib,
  pkgs,
  isDarwin,
  isLinux,
  ...
}:

let
  maudfmt = pkgs.rustPlatform.buildRustPackage {
    pname = "maudfmt";
    version = "0.1.9";
    doCheck = false; # bypass tests that fail due to different source tree layout.
    src = pkgs.fetchFromGitHub {
      owner = "jeosas";
      repo = "maudfmt";
      rev = "d72b822023dad4d70e2a78e2345ee326050f6e47";
      hash = "sha256-uDpVczivGCHafJ8k4vT+rgXvFRws5UcJlKq2WXHXHzU=";
    };
    cargoHash = "sha256-k7ZZQBsa72jlHSunFrg8wQsmJ/ICJK94/NVK9DQr12A=";
  };

  # The Go linux/arm64 race detector accepts only a 48-bit VMA. Asahi kernels
  # (16K pages, VA_BITS_52) give a 47-bit VMA, so `go test -race` stops at start.
  # LLVM 2930d9f accepts 47 bits: https://github.com/llvm/llvm-project/pull/220040
  # Remove when Go ships this LLVM fix: https://github.com/golang/go/issues/81638
  goRaceSyso = pkgs.stdenv.mkDerivation {
    pname = "go-race-syso";
    version = "0-unstable-2026-09-03";
    src = pkgs.fetchFromGitHub {
      owner = "llvm";
      repo = "llvm-project";
      rev = "2930d9f4295571c01469741d8dc18ea0c4fd7ab5";
      sparseCheckout = [ "compiler-rt" ];
      hash = "sha256-iKyCXHqNQNoJdZkwPh6+mINaoKlXeFH6jvSvo9yNV7k=";
    };
    sourceRoot = "source/compiler-rt/lib/tsan/go";
    # flags from golang.org/x/build/cmd/racebuild for linux/arm64. racebuild adds no hardening.
    hardeningDisable = [ "all" ];
    buildPhase = ''
      CC=gcc EXTRA_CFLAGS=-mno-outline-atomics bash buildgo.sh
    '';
    installPhase = ''
      install -Dm644 -t $out race_linux_arm64.syso
    '';
  };
  goRace = pkgs.go_1_27.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      cp ${goRaceSyso}/race_linux_arm64.syso src/runtime/race/
    '';
  });
in
{
  home.packages =
    with pkgs;
    (lib.optionals isDarwin [
      docker-compose
    ])
    ++ (lib.optionals isLinux [
      glibc # golangci-lint ?
      vokoscreen-ng # screencasting

      # ssh key related
      gcr_4
      seahorse
    ])
    ++ [
      bats
      shellcheck
      shfmt

      air # hot reload Go apps
      buf
      delve
      gofumpt
      golangci-lint
      gotools
      templ
      graphviz # go tool pprof -http localhost:8080 ./profile.out

      hugo

      go-jsonnet
      jsonnet-bundler

      lua
      luarocks
      stylua

      write-good
      nodejs_24 # neovim
      # wrangler # Cloudflare # FIXME, broken, nixpkgs issue

      maudfmt
      bacon
      cargo-audit
      clang
      gdb
      kache # Compiler cache for Rust, C/C++, CUDA, alternative to sccache
      lldb_19 # lldb_21 not supported - crashes.
      # https://github.com/mrcjkb/rustaceanvim?tab=readme-ov-file#using-codelldb-for-debugging
      # vscode-extensions.vadimcn.vscode-lldb # `codelldb` not found in path, TODO

      # https://nixos.wiki/wiki/FAQ/I_installed_a_library_but_my_compiler_is_not_finding_it._Why%3F
      # `nix-shell -p pkg-config openssl`
      # pkg-config
      # openssl

      # managed by rustup in ~/.rustup/
      # cargo
      # clippy
      # rustc
      # rustfmt # rustup component add rustfmt
      # rust-analyzer # rustup component add rust-analyzer
      rustup
      (lib.hiPrio gcc)

      sql-formatter
      sqlitebrowser

      zig

      python314 # neovim # https://docs.python.org/3/
      python314Packages.black
      python314Packages.flake8
      python314Packages.isort
      python314Packages.pylint
      python314Packages.pip
      python314Packages.pynvim
      python314Packages.debugpy
      python314Packages.pytest
      python314Packages.uv # package manager

      # DO: npm install -D tailwindcss postcss-cli @fullhuman/postcss-purgecss
      # RUN: npx {tailwindcss, postcss, etc} --help
      # WARNING: Below packages need to be in node_modules dir, not nix store.
      # tailwindcss
      # autoprefixer
      # postcss-cli

      # clouds
      awscli2
      aws-vault # TODO: convert nixpkgs to maintained fork.
      # azure?
      # google-cloud-sdk # gsutil, etc
      flyctl # fly.io
      # pulumi-bin # has to build each nixpkgs update, slow, nix-shell -p pulumi-bin as need.
      gh

      opentofu
      terraform

      # kubernetes
      kubectl
      kubectx
      kubeval
    ];

  # On Darwin, use of `docker` in scripts will fail to match an alias or function named docker.
  # Perhaps worth moving from Podman to Colima or the new Apple native docker containerization?
  home.file.".local/bin/docker" = lib.mkIf isDarwin { source = ../../dotfiles/docker; };

  programs.bash.shellAliases = {
    # docker compose supports buildx, docker-compose does not.
    dco = if isDarwin then "docker-compose" else "docker compose";
    k = "kubectl";
    # podman docker host export
    # https://podman-desktop.io/docs/migrating-from-docker/using-the-docker_host-environment-variable
    pdh = "export DOCKER_HOST=unix://$(podman machine inspect --format '{{.ConnectionInfo.PodmanSocket.Path}}')";
  };

  programs.bash.initExtra = ''
    source <(kubectl completion bash) # set up autocomplete in bash into the current shell, bash-completion package should be installed first.
    complete -F __start_kubectl k
  '';

  programs.go = {
    enable = true;
    package = lib.mkDefault (
      if isLinux && pkgs.stdenv.hostPlatform.isAarch64 then goRace else pkgs.go_1_27
    );
    # export GOPRIVATE=github.com/karlskewes/*
    env.GOPRIVATE = [ "github.com/karlskewes/*" ];
    # use the Go from Nix. Never download the toolchain that a go.mod asks for.
    env.GOTOOLCHAIN = "local";
  };

  # Tell rust to use kache, defaults 50GB in ~/.cache/kache
  home.file.".cargo/config.toml".text = ''
    [build]
    rustc-wrapper = "${pkgs.kache}/bin/kache"
  '';
}
