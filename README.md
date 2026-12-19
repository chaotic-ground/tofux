# tofux

Run [OpenTofu](https://opentofu.org) on [Termux](https://termux.dev) with
the providers your project already uses, without changing your project or its
lock file.

```console
$ pkg install opentofu proot jq unzip
$ curl -fsSLo $PREFIX/bin/tofux https://raw.githubusercontent.com/chaotic-ground/tofux/main/tofux
$ chmod +x $PREFIX/bin/tofux
$ tofux init
$ tofux plan
```

`tofux` takes the same arguments as `tofu`. You can `alias tofu=tofux` if you
like.

## The problem

Termux ships a native `tofu` (`android_arm64`), and it works. Providers are a
different story: they are released for `linux`, `darwin`, `windows` and
`freebsd`, never for `android`, so `tofu init` stops with

```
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

1. **On `init`**, for every provider in `.terraform.lock.hcl`, it downloads the
   `linux` build for your CPU from the provider's registry, checks its SHA-256
   against the hashes in the lock file, and puts it in a
   [filesystem mirror](https://opentofu.org/docs/cli/config/config-file/#provider-installation)
   under the `android` platform name. tofu is pointed at that mirror for those
   providers only. A package that matches no hash in the lock file is refused.
2. **On every command**, it runs `tofu` under
   [proot](https://proot-me.github.io) with `$PREFIX/etc/resolv.conf` bound to
   `/etc/resolv.conf`, and sets `SSL_CERT_FILE` to `$PREFIX/etc/tls/cert.pem`.
   No root needed.
3. **The lock file stays as committed.** tofu checks installed providers
   against the `h1:` hashes of the lock file. A lock file made on another
   platform usually lists the `zh:` hash of the `linux_arm64` package (which
   is what tofux verifies) but not its `h1:` hash. tofux adds that `h1:` hash
   while tofu runs and removes it afterwards, restoring the file byte for
   byte. If a run is killed before it can clean up, the next run does it.

Downloaded providers are kept in `~/.cache/tofux/mirror` and checked against
the lock file again on each `init`.

## Starting a new project

With no lock file, `tofux init` first runs
`tofu providers lock -platform=linux_arm64` to create one.

To add a provider to a project that has a lock file, lock it first, listing
the platforms your team uses:

```console
$ tofu providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_arm64
$ tofux init
```

`tofux init -upgrade` cannot pick new versions, because tofux only offers what
the lock file names. Upgrade with `tofu providers lock`, then run
`tofux init`.

## Configuration

| Variable            | Default                      |                                  |
| ------------------- | ---------------------------- | -------------------------------- |
| `TOFUX_TOFU`        | `tofu` in `PATH`             | tofu binary to run               |
| `TOFUX_CACHE_DIR`   | `~/.cache/tofux`             | provider mirror and run state    |
| `TOFUX_RESOLV_CONF` | `$PREFIX/etc/resolv.conf`    | file bound to `/etc/resolv.conf` |
| `SSL_CERT_FILE`     | `$PREFIX/etc/tls/cert.pem`   | CA bundle                        |

Your CLI config (`TF_CLI_CONFIG_FILE`, `~/.tofurc` or `~/.terraformrc`) is
kept, so credentials and `plugin_cache_dir` still apply. If it has its own
`provider_installation` block, tofux stops rather than guess how to merge it.

## Limits

- Only providers that publish a `linux` build for your CPU work. tofux says
  so when one does not.
- Providers that need more of a Linux system than DNS and CA certificates
  (for example ones that call external programs) may still fail.
- proot makes tofu a little slower.

## Why not package providers for Termux?

Thousands of providers exist, each pinned to exact versions by lock files, and
a binary built by Termux would not match the hashes your team has committed.
Running the upstream builds keeps the lock file meaningful.

## License

[MIT](LICENSE)
