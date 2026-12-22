# tofux

Run [OpenTofu](https://opentofu.org) on [Termux](https://termux.dev) with
the providers your project already uses, without changing your project or its
lock file.

```sh
pkg install opentofu proot unzip
curl -fsSLo $PREFIX/bin/tofux https://github.com/chaotic-ground/tofux/releases/latest/download/tofux
chmod +x $PREFIX/bin/tofux
tofux init
tofux plan
```

`tofux` takes the same arguments as `tofu`. You can `alias tofu=tofux` if you
like.

## The problem

Termux ships a native `tofu` (`android_arm64`), and it works. Providers are a
different story: they are released for `linux`, `darwin`, `windows` and
`freebsd`, never for `android`, so `tofu init` stops with

```text
Provider registry.opentofu.org/hashicorp/http v3.4.5 does not have a package
available for your current platform, android_arm64.
```

The `linux_arm64` builds are statically linked Go programs and run on Android
as they are. But they look for two files that Android does not have:

- `/etc/resolv.conf`, so DNS falls back to `[::1]:53` and fails:
  `lookup example.com on [::1]:53: read: connection refused`;
- the system CA bundle under `/etc/ssl`, so TLS fails:
  `x509: certificate signed by unknown authority`.

Termux has both, under `$PREFIX/etc`.

## What tofux does

1. **On `init`**, it runs `tofu providers lock -platform=linux_arm64` (or your
   CPU's equivalent). That keeps the versions already in
   `.terraform.lock.hcl`, adds providers that are not locked yet, and records
   the checksums of their Linux packages, as it would on any Linux machine.
   This step is skipped when it has nothing to add: every provider the
   configuration needs is locked, and each one is either known to have an
   `android` build or already in the mirror with its checksum in the lock
   file. With `-upgrade`, it locks the newest versions the constraints allow
   instead (see [Upgrading](#upgrading)). Then, for every locked provider:
   - if the provider's registry has an `android` build of that version, tofu
     installs it as usual;
   - otherwise tofux downloads the `linux` build, checks its SHA-256 against
     the lock file, and puts it in a
     [filesystem mirror](https://opentofu.org/docs/cli/config/config-file/#provider-installation)
     under the `android` platform name. tofu installs those providers from
     the mirror only. A package that matches no hash in the lock file is
     refused.
2. **On every command**, it runs `tofu` under
   [proot](https://proot-me.github.io) with `$PREFIX/etc/resolv.conf` bound to
   `/etc/resolv.conf`, and sets `SSL_CERT_FILE` to `$PREFIX/etc/tls/cert.pem`.
   No root needed.

Downloaded providers are kept in `~/.cache/tofux/mirror` and checked against
the lock file again on each `init`. Whether a provider version has an
`android` build is asked once and remembered in `~/.cache/tofux/android`,
and a provider already in the mirror costs no request at all, to stay clear
of registry rate limits.

## The lock file

After `tofux init`, the lock file may have new `h1:` lines: the checksums
that `tofu providers lock -platform=linux_arm64` records. With
registry.opentofu.org, that is usually one `h1:` per platform the provider is
released for. For a provider with an `android` build, tofu also records the
`h1:` of that package when it installs it. Versions do not change unless you
ask for `-upgrade`. Commit them like any other lock file update.

### Upgrading

`tofux init -upgrade` upgrades the providers (and modules) as `tofu init
-upgrade` would. tofu can only install from the mirror what tofux put there,
so tofux picks the versions itself first:

1. It moves the lock file aside and runs `tofu providers lock
   -platform=linux_arm64` (or your CPU's equivalent), which locks the newest
   version each constraint allows, with checksums from the registry.
2. A provider whose version did not change gets its old block back, as it
   was, so checksums other machines recorded stay.
3. It then places the providers in the mirror and runs `tofu init -upgrade`
   as usual. tofux prints each version it changes.

If anything fails, the lock file is put back as it was. Until tofu succeeds,
the original is kept next to it as `.terraform.lock.hcl.tofux-old`.

If tofux is killed before that, for example because Android stopped Termux,
the next `tofux init` (with or without `-upgrade`) puts the original back
first. A lock file that is there by then is not lost: it is kept as
`.terraform.lock.hcl.tofux-new`, which you can delete if you do not need it.

## Configuration

| Variable            | Default                      |                                  |
| ------------------- | ---------------------------- | -------------------------------- |
| `TOFUX_TOFU`        | `tofu` in `PATH`             | tofu binary to run               |
| `TOFUX_CACHE_DIR`   | `~/.cache/tofux`             | provider mirror and answers      |
| `TOFUX_RESOLV_CONF` | `$PREFIX/etc/resolv.conf`    | file bound to `/etc/resolv.conf` |
| `SSL_CERT_FILE`     | `$PREFIX/etc/tls/cert.pem`   | CA bundle                        |

Your CLI config (`TF_CLI_CONFIG_FILE`, `~/.tofurc` or `~/.terraformrc`) is
kept, so credentials and `plugin_cache_dir` still apply. If it has its own
`provider_installation` block and some provider needs the mirror, tofux stops
rather than guess how to merge them.

## Limits

- Only providers that publish an `android` or `linux` build for your CPU
  work. tofux says so when one has neither.
- Providers that need more of a Linux system than DNS and CA certificates
  (for example ones that call external programs) may still fail.
- proot makes tofu a little slower.

## FAQ

### Why not package providers for Termux?

Thousands of providers exist, each pinned to exact versions by lock files, and
a binary built by Termux would not match the hashes your team has committed.
Running the upstream builds keeps the lock file meaningful.

### Why not run the Linux build of tofu under proot instead?

That works too. OpenTofu's `linux_arm64` build is a static Go program like
the providers, and under the same proot binding and `SSL_CERT_FILE` it
installs `linux` providers on its own, checks their signatures, and upgrades
them, with no mirror:

```sh
SSL_CERT_FILE=$PREFIX/etc/tls/cert.pem \
  proot -b $PREFIX/etc/resolv.conf:/etc/resolv.conf ./tofu init
```

tofux exists for the tofu that `pkg` installs: it stays the one Termux builds
and updates with `pkg upgrade`, and you do not have to fetch, verify and
update a second tofu by hand. The trade-off is the mirror, which tofu calls
"unauthenticated" because tofux checks it against the lock file rather than
the provider's signature. If you would rather keep a Linux tofu up to date
yourself, you do not need tofux.

Both can share a working directory and its lock file. Each installs providers
for its own platform (`android_*` or `linux_*`) side by side under
`.terraform`, so the first command after switching may ask you to run `init`
once.

### Why not proot-distro?

[proot-distro](https://github.com/termux/proot-distro) gives you a whole
Linux distribution, where tofu and its providers install as on any Linux
machine. It also means downloading and keeping up a second system, with its
own packages, shell and home directory, and entering it (or binding your
files into it) every time you run tofu. tofux runs the Termux tofu on your
Termux files and only borrows two files from Termux, so nothing else has to
change.

## Building

tofux is written in [Amber](https://amber-lang.com), which compiles to Bash.
The released `tofux` script is built by CI from `src/main.ab` with Amber
0.6.0-alpha. It reads lock files with
[amber-hcl-read](https://github.com/chaotic-ground/amber-hcl-read) and registry
answers with [ambeson](https://github.com/chaotic-ground/ambeson), which
[Jura](https://github.com/chaotic-ground/jura) installs:

```sh
jura install
./build.sh
```

`build.sh` runs `amber build` and gives the script a Termux shebang, so it runs
without termux-exec. The version is in `Jura.toml`; `jura install` passes it to
the code. Releases are made with
[release-please](https://github.com/googleapis/release-please): merging its
release pull request publishes a release with the built script.

## License

[MIT](LICENSE)
