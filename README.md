# tofux

Run [OpenTofu](https://opentofu.org) on [Termux](https://termux.dev) with the
providers your project already uses, without changing your project.

```console
$ pkg install proot curl jq unzip gnupg
$ curl -fsSLo $PREFIX/bin/tofux https://github.com/chaotic-ground/tofux/releases/latest/download/tofux
$ chmod +x $PREFIX/bin/tofux
$ tofux init
$ tofux plan
```

`tofux` takes the same arguments as `tofu`. You can `alias tofu=tofux` if you
like. The first run installs the latest OpenTofu release.

## The problem

Termux ships a native `tofu` (`android_arm64`), but providers are released for
`linux`, `darwin`, `windows` and `freebsd`, never for `android`, so
`tofu init` stops with

```
Provider registry.opentofu.org/hashicorp/http v3.4.5 does not have a package
available for your current platform, android_arm64.
```

The `linux_arm64` builds of tofu and of the providers are statically linked Go
programs and run on Android as they are. But they look for two files that
Android does not have:

- `/etc/resolv.conf`, so DNS falls back to `[::1]:53` and fails:
  `lookup example.com on [::1]:53: read: connection refused`;
- the system CA bundle under `/etc/ssl`, so TLS fails:
  `x509: certificate signed by unknown authority`.

Termux has both, under `$PREFIX/etc`.

## What tofux does

1. It installs the official `linux` build of OpenTofu from
   [its releases](https://github.com/opentofu/opentofu/releases). The
   `SHA256SUMS` file must carry a valid GPG signature by the OpenTofu key
   (`E3E6E43D84CB852EADB0051D0C0AF313E5FD9F80`), and the zip must match it,
   or nothing is installed.
2. It runs that `tofu` under [proot](https://proot-me.github.io) with
   `$PREFIX/etc/resolv.conf` bound to `/etc/resolv.conf`, and sets
   `SSL_CERT_FILE` to `$PREFIX/etc/tls/cert.pem`. No root needed.

tofu then sees an ordinary `linux_arm64` machine: it installs `linux`
providers from their registries, checks them against `.terraform.lock.hcl`,
and records their checksums as it would on any Linux machine. `init -upgrade`,
`providers lock` and the rest work as usual. The Termux `opentofu` package is
not used.

## OpenTofu versions

Releases are kept in `~/.local/share/tofux/tofu/<version>`.

```console
$ tofux --wrapper-install          # install the latest release, make it the default
$ tofux --wrapper-install 1.10.7   # install a given release, make it the default
$ TOFUX_TOFU_VERSION=1.10.7 tofux plan   # use a release for one command
```

## Configuration

| Variable             | Default                      |                                  |
| -------------------- | ---------------------------- | -------------------------------- |
| `TOFUX_TOFU_VERSION` | the default release          | OpenTofu version to run          |
| `TOFUX_TOFU`         | (none)                       | tofu binary to run instead       |
| `TOFUX_HOME`         | `~/.local/share/tofux`       | where OpenTofu is kept           |
| `TOFUX_RESOLV_CONF`  | `$PREFIX/etc/resolv.conf`    | file bound to `/etc/resolv.conf` |
| `SSL_CERT_FILE`      | `$PREFIX/etc/tls/cert.pem`   | CA bundle                        |

## Limits

- Only providers that publish a `linux` build for your CPU work.
- Providers that need more of a Linux system than DNS and CA certificates
  (for example ones that call external programs) may still fail.
- proot makes tofu a little slower.

## Why not package providers for Termux?

Thousands of providers exist, each pinned to exact versions by lock files, and
a binary built by Termux would not match the hashes your team has committed.
Running the upstream builds keeps the lock file meaningful.

## Upgrading from tofux 0.1

tofux 0.1 used Termux's `tofu` with a provider mirror in `~/.cache/tofux`.
That directory is no longer used and can be deleted. Run `tofux init` again in
each project so `.terraform` holds `linux` providers.

## Building

tofux is written in [Amber](https://amber-lang.com), which compiles to Bash.
The released `tofux` script is built by CI from `tofux.ab` with Amber
0.6.0-alpha:

```console
$ ./build.sh
```

`build.sh` runs `amber build` and gives the script a Termux shebang, so it runs
without termux-exec. Pushing a `v*` tag publishes a release with the built
script.

## License

[MIT](LICENSE)
