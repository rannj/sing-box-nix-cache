{
  lib,
  buildGoModule,
  fetchFromGitHub,
  installShellFiles,
  coreutils,
  gnumake,
  clang,
  linuxHeaders,
  llvmBintools,
}: let
  source = builtins.fromJSON (builtins.readFile ./source.json);
in
  buildGoModule (finalAttrs: {
    pname = "sing-box";
    version = "${source.version}-reF1nd";

    src = fetchFromGitHub {
      owner = source.owner or "CHIZI-0618";
      repo = source.repo or "sing-box";
      rev = source.rev;
      hash = source.srcHash;
    };

    vendorHash = source.vendorHash;
    proxyVendor = true;

    tags =
      [
        "with_ebpf"
        "with_quic"
        "with_clash_api"
        "with_wireguard"
        "with_tailscale"
        "with_naive_outbound"
        "badlinkname"
        "tfogo_checklinkname0"
      ]
      ++ lib.optionals ((source.owner or "") == "MiChongs") [
        "with_xhttp"
      ];

    subPackages = [
      "cmd/sing-box"
    ];

    env = {
      CGO_ENABLED = 1;
      CGO_LDFLAGS = "-fuse-ld=lld";
      GOAMD64 = "v3";
    };

    nativeBuildInputs = [
      installShellFiles
      gnumake
      clang
      llvmBintools
    ];

    preBuild = ''
      # Newer sources use sing-ebpf's embedded objects from the module proxy.
      # Older sources still require in-tree BPF generation.
      if [[ -d common/ebpf ]]; then
        bpfSysroot="$(mktemp -d)"
        mkdir -p "$bpfSysroot/usr"
        ln -s ${linuxHeaders}/include "$bpfSysroot/usr/include"

        make -C common/ebpf generate \
          BPF_CLANG=${clang}/bin/clang \
          BPF_STRIP=${llvmBintools}/bin/strip \
          BPF_OBJCOPY=${llvmBintools}/bin/objcopy \
          BPF_SYSROOT="$bpfSysroot" \
          BPF_UAPI_ARCH_INCLUDE=${linuxHeaders}/include \
          BPF_SYSTEM_INCLUDE=${linuxHeaders}/include
      fi
    '';

    ldflags = [
      "-X=github.com/sagernet/sing-box/constant.Version=${finalAttrs.version}"
      "-X=runtime.godebugDefault=multipathtcp=0,tlssha1=1"
      "-checklinkname=0"
    ];

    passthru.upstreamLdflags = "-X runtime.godebugDefault=multipathtcp=0,tlssha1=1 -checklinkname=0";

    postInstall = ''
      installShellCompletion release/completions/sing-box.{bash,fish,zsh}

      substituteInPlace release/config/sing-box{,@}.service \
        --replace-fail "/usr/bin/sing-box" "$out/bin/sing-box" \
        --replace-fail "/bin/kill" "${coreutils}/bin/kill"
      install -Dm444 -t "$out/lib/systemd/system/" release/config/sing-box{,@}.service

      if [[ -f release/config/sing-box.rules ]]; then
        install -Dm444 release/config/sing-box.rules "$out/share/polkit-1/rules.d/sing-box.rules"
      fi
      if [[ -f release/config/sing-box-split-dns.xml ]]; then
        install -Dm444 release/config/sing-box-split-dns.xml "$out/share/dbus-1/system.d/sing-box-split-dns.conf"
      fi

      if [[ ! -x "$out/bin/sing-box" ]]; then
        echo "sing-box build did not install $out/bin/sing-box" >&2
        exit 1
      fi
    '';

    meta = {
      homepage = "https://github.com/${source.owner or "CHIZI-0618"}/${source.repo or "sing-box"}";
      changelog = "https://github.com/${source.owner or "CHIZI-0618"}/${source.repo or "sing-box"}/blob/${source.rev}/docs/changelog.md";
      description = "Universal proxy platform";
      license = lib.licenses.gpl3Plus;
      mainProgram = "sing-box";
      platforms = ["x86_64-linux"];
    };
  })
