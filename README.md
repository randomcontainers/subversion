# Apache Subversion

Container images with the [Apache Subversion](https://subversion.apache.org/) client and its repository tools. `svn` checks out, commits, branches and merges over `https://`, `svn://` and `svn+ssh://`, and `svnadmin`, `svnrdump`, `svnsync` and the other tools create, back up and mirror repositories. Subversion is compiled from the signed release tarball on Ubuntu or Alpine. The default image adds the OpenSSH client, for `svn+ssh://`. The images are rebuilt when Subversion publishes a release and when the base image changes, for `linux/amd64` and `linux/arm64`.

This is an unofficial build, not affiliated with or endorsed by the Apache Software Foundation, which owns the Apache Subversion trademark, or the Apache Subversion project. Report problems with the image in this repository and problems with Subversion itself [to the Subversion project](https://subversion.apache.org/reporting-issues.html).

## Quick start

Check out a project into `project` in the current directory:

```sh
docker run --rm -it --user "$(id -u):$(id -g)" -v "$PWD:/work" \
  ghcr.io/randomcontainers/subversion checkout https://svn.example.com/repo/trunk project
```

Then run `svn` in the working copy, for example to commit:

```sh
docker run --rm -it --user "$(id -u):$(id -g)" -v "$PWD/project:/work" \
  ghcr.io/randomcontainers/subversion commit --username <name> -m 'Update the changelog'
```

With `-it`, svn asks for the password when the server wants one. The Ubuntu images have no text editor, so give the log message with `-m` or `-F`. On Alpine, `-e SVN_EDITOR=vi` opens BusyBox vi.

`svn checkout` writes working copies that Subversion 1.8 and later can use. `--store-pristine=no`, new in Subversion 1.15, leaves out the second copy of every file under `.svn` and fetches it from the server when it is needed. Only Subversion 1.15 and later can use such a working copy.

## Passwords and configuration

In a CI job, pass the password on standard input:

```sh
printf '%s\n' "$SVN_PASSWORD" | docker run --rm -i --user "$(id -u):$(id -g)" -v "$PWD:/work" \
  ghcr.io/randomcontainers/subversion checkout --non-interactive --no-auth-cache \
  --username ci --password-from-stdin https://svn.example.com/repo/trunk project
```

svn keeps its configuration, saved user names and accepted certificates in `~/.subversion`, which is removed with the container. To use your own, mount the directory and pass `--config-dir`:

```sh
docker run --rm -it --user "$(id -u):$(id -g)" -v "$PWD:/work" -v "$HOME/.subversion:/svn" \
  ghcr.io/randomcontainers/subversion update --config-dir /svn
```

This build has no GNOME Keyring or KWallet support, so a password saved there on the host is not found. It can save a password in the configuration directory, in plain text. svn asks before it does that, and never saves one with `--non-interactive` or without a terminal unless `store-plaintext-passwords = yes` is set in the `servers` file. When an earlier run saved only the user name, svn does not add the password later; delete the files in `auth/svn.simple` in the configuration directory first.

HTTPS certificates are checked against the distro's CA store. For a server with a certificate from your own CA, mount the CA certificate and add `--config-option servers:global:ssl-authority-files=<path in the container>`. Only the Ubuntu images support Kerberos logins over HTTPS (Negotiate), because Alpine builds the serf library without GSSAPI.

## Repositories over SSH

The default image has the OpenSSH client, which svn runs for `svn+ssh://` URLs. Pass your ssh-agent, and a `known_hosts` file through `SVN_SSH`, because ssh does not find your `~/.ssh` in the container:

```sh
docker run --rm -it --user "$(id -u):$(id -g)" -v "$PWD:/work" \
  -v "$SSH_AUTH_SOCK:/agent.sock" -e SSH_AUTH_SOCK=/agent.sock \
  -v "$HOME/.ssh/known_hosts:/known_hosts:ro" -e SVN_SSH='ssh -q -o UserKnownHostsFile=/known_hosts' \
  ghcr.io/randomcontainers/subversion checkout svn+ssh://<user>@<host>/<path>/trunk project
```

On Docker Desktop, mount `/run/host-services/ssh-auth.sock` instead of `$SSH_AUTH_SOCK`. To use a key file instead of the agent, mount it and add `-i <path in the container>` to `SVN_SSH`. For a server on another port, add `-p <port>` to `SVN_SSH`; a port in the URL does not work, because svn hands it to ssh as part of the host name. Without `-q`, ssh prints a message each time svn closes the connection.

## Repository tools

The other programs run with `--entrypoint`. Dump a remote repository to a file, then load it into a new local one:

```sh
docker run --rm --entrypoint svnrdump ghcr.io/randomcontainers/subversion \
  dump -q https://svn.example.com/repo > repo.dump
docker run --rm --user "$(id -u):$(id -g)" -v "$PWD:/work" --entrypoint svnadmin \
  ghcr.io/randomcontainers/subversion create repo
docker run --rm -i --user "$(id -u):$(id -g)" -v "$PWD:/work" --entrypoint svnadmin \
  ghcr.io/randomcontainers/subversion load -q repo < repo.dump
```

| Program | Use |
|---|---|
| `svn` | the client |
| `svnadmin` | create, verify, dump and load a local repository |
| `svnlook` | inspect a local repository |
| `svnrdump` | dump and load a repository over the network |
| `svnsync` | keep a read-only mirror of a repository |
| `svndumpfilter` | drop paths from a dump file |
| `svnmucc` | make several changes on the server in one commit, without a working copy |
| `svnversion` | print the revision of a working copy, for version strings |
| `svnserve` | serve repositories over `svn://` |

svn also opens a repository under `/work` directly, as `file:///work/<repository>`. Pass `--username` when you commit that way. The UID you give with `--user` usually has no name in the container, and the commit then has an empty author.

`svnserve` is there for tests and migrations. It does not run unless you start it:

```sh
docker run --rm -p 127.0.0.1:3690:3690 --user "$(id -u):$(id -g)" -v "$PWD:/work" \
  --entrypoint svnserve ghcr.io/randomcontainers/subversion -d --foreground -r /work
```

This serves every repository in the current directory, such as `svn://127.0.0.1/repo`. Everyone can read and nobody can commit until you set up users in the repository's `conf/svnserve.conf`. The `svn://` protocol is not encrypted.

## What is in the image

- The nine programs above in `/usr/local/bin`, and the `libsvn` libraries they share in `/usr/local/lib`.
- serf, APR, SQLite, lz4, utf8proc, Expat and zlib from the distro. The copies of lz4 and utf8proc in Subversion's tarball are not used.
- In the default image, the OpenSSH client (`ssh`, `scp`, `ssh-add`, `ssh-agent`, `ssh-keygen` and the other client programs) in `/usr/local`, from [randomcontainers/openssh-client](https://github.com/randomcontainers/openssh-client).

Not included: the Apache httpd modules, the Python, Perl, Ruby and Java bindings (so `git svn` cannot use this build), Cyrus SASL, message translations, and Subversion's `svnbench` and `svnfsfs`.

## Default or slim

Use the default image (`latest`) for general work: it reaches repositories over HTTPS, `svn://` and SSH. `slim` has the same Subversion without the OpenSSH client. Use it as the base for your own image, or when you do not need `svn+ssh://`.

The default image is also published as `ghcr.io/randomcontainers/subversion-openssh-client`, built in the [subversion-openssh-client](https://github.com/randomcontainers/subversion-openssh-client) repository with the same contents and a different digest.

## Tags

`<version>` is a Subversion release such as `1.15.0`. `<minor>` and `<major>` are its shorter forms, `1.15` and `1`, and follow the newest release in that series. Only the newest release is built, so `<minor>` stops moving when the next minor release comes out.

| Default (with the OpenSSH client) | Slim | Base |
|---|---|---|
| `latest`, `<version>`, `<minor>`, `<major>` | `slim`, `<version>-slim`, `<minor>-slim`, `<major>-slim` | Ubuntu |
| `ubuntu`, `<version>-ubuntu`, `<minor>-ubuntu`, `<major>-ubuntu` | `slim-ubuntu`, `<version>-slim-ubuntu`, `<minor>-slim-ubuntu`, `<major>-slim-ubuntu` | Ubuntu |
| `<version>-ubuntu26.04` | `<version>-slim-ubuntu26.04` | Ubuntu 26.04 |
| `alpine`, `<version>-alpine`, `<minor>-alpine`, `<major>-alpine` | `slim-alpine`, `<version>-slim-alpine`, `<minor>-slim-alpine`, `<major>-slim-alpine` | Alpine |
| `<version>-alpine3.24` | `<version>-slim-alpine3.24` | Alpine 3.24 |

The images are currently built on Ubuntu 26.04 and Alpine 3.24. Tags without a distro version move to the next distro release when the project does; tags ending in `ubuntu26.04` or `alpine3.24` stay on that release and are no longer rebuilt once the project moves to the next one. Every tag of the current Subversion version, including the exact version, is rebuilt in place (see [Updates](#updates)), so pin a digest when you need the same bytes every time.

## Platforms

`linux/amd64` and `linux/arm64`, for both Ubuntu and Alpine. Both are compiled natively on GitHub-hosted runners, without emulation.

## Files and permissions

The working directory is `/work`. The image runs as UID 1000, and any other UID works too: `HOME` is then `/`, where svn cannot create `.subversion`, so it uses its default settings and saves nothing. svn writes files with the UID it runs as, so run it as your own user:

| Runtime | Flag |
|---|---|
| Docker on Linux (rootful), GitHub Actions | `--user "$(id -u):$(id -g)"` |
| Rootless Podman | `--userns=keep-id` |
| Rootless Docker | `--user 0:0` (root in the container is your user on the host) |
| Docker Desktop on macOS or Windows | none, file ownership is mapped for you |

Mount the root of the working copy, the directory that has `.svn` in it. svn does not recognize a subdirectory mounted on its own.

## Extending the slim image

Use a `slim` tag as the base for your own image. `slim`, `slim-ubuntu` and `slim-alpine` follow new Subversion releases and are rebuilt when the base image changes. The packages Subversion needs are listed in `/usr/local/share/randomcontainers/subversion/runtime-deps`. Switch to root to install more, then back. This adds an editor for log messages:

```dockerfile
FROM ghcr.io/randomcontainers/subversion:slim-ubuntu@sha256:...
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends nano \
 && rm -rf /var/lib/apt/lists/*
ENV SVN_EDITOR=nano
USER 1000:1000
```

On Alpine, start from `slim-alpine` and use `apk add --no-cache nano`. The entrypoint is `["tini", "--", "svn"]`; set your own `ENTRYPOINT` if your image runs something else. To pick up new Subversion releases and base image fixes, let Dependabot or Renovate update the digest in your `FROM` line.

## Verifying

Each image has a build provenance attestation from this repository's GitHub Actions run, signed by the shared build workflow in `randomcontainers/ci`:

```sh
gh attestation verify oci://ghcr.io/randomcontainers/subversion:latest \
  --repo randomcontainers/subversion --signer-repo randomcontainers/ci
```

Each image also has a keyless cosign signature from the same workflow, for admission controllers that check cosign signatures:

```sh
cosign verify ghcr.io/randomcontainers/subversion:latest \
  --certificate-identity https://github.com/randomcontainers/ci/.github/workflows/build.yml@refs/tags/v1 \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-repository randomcontainers/subversion
```

Images from `ghcr.io/randomcontainers/subversion-openssh-client` are built in [randomcontainers/subversion-openssh-client](https://github.com/randomcontainers/subversion-openssh-client), so use `randomcontainers/subversion-openssh-client` in `--repo` and `--certificate-github-workflow-repository`.

Each platform image also carries an SPDX SBOM that lists every distro package with its version:

```sh
docker buildx imagetools inspect ghcr.io/randomcontainers/subversion:latest --format '{{ json .SBOM }}'
```

Before compiling, the build checks the tarball against the SHA-256 recorded in `package.yml` and checks its signatures. Several people sign each Subversion release, and not always the same ones. [`scripts/verify-release.sh`](scripts/verify-release.sh) requires at least one good signature from a key in `keys/subversion-release.gpg` and stops at any bad one. The keyring has the keys of the four people who signed 1.15.0, taken from the project's [KEYS](https://downloads.apache.org/subversion/KEYS) file:

| Signer | Key fingerprint |
|---|---|
| Evgeny Kotkov | `E7B2 A7F4 EC28 BE9F F8B3 8BA4 B64F FF12 09F9 FA74` |
| Timofei Zhakov | `B593 8A45 4FEA DBD4 3565 E85F 2A56 BB63 2286 4335` |
| Nathan Hartman | `3F8E 467C B336 6E30 13E1 120D 583F 00AD F981 C39F` |
| Branko Čibej | `4BD6 0AD3 0B89 DDDC BD7B 4F72 96D0 F4F5 3675 8105` |

## Updates

The project checks the tags of [apache/subversion](https://github.com/apache/subversion/tags), the mirror of Subversion's repository, several times a day. A release is picked up once its tag is 24 hours old and its tarball and signatures are in the [Apache archive](https://archive.apache.org/dist/subversion/). The new version and the tarball's SHA-256 are then committed to `package.yml` and the images are rebuilt. A release signed only with keys that are not in `keys/subversion-release.gpg` fails to build until one of them is added. Only the newest release is built; tags of older versions stay as they were last built.

The images of the current version are also rebuilt when the Ubuntu or Alpine base image changes, the default ones when a new OpenSSH client image is published, and all of them at least every 7 days, so distro security fixes, including those for serf and OpenSSL, reach the current tags.

## Building

```sh
docker build -f Dockerfile.ubuntu --target slim \
  --build-arg VERSION=<version> \
  --build-arg SOURCE_SHA256=<sha256 from package.yml> \
  -t subversion:local .
```

Use `Dockerfile.alpine` for the Alpine image. `--build-arg JOBS=<n>` limits the number of parallel compile jobs. The default image is generated from the `combos` entry in `package.yml` by [randomcontainers/ci](https://github.com/randomcontainers/ci).

## Licenses

Subversion is licensed under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0). Two parts of its libraries come from elsewhere: the parser for X.509 certificates is derived from TropicSSL (BSD-3-Clause), and the table of character widths is by Markus Kuhn (HPND-Markus-Kuhn). The image's license label is `Apache-2.0 AND BSD-3-Clause AND HPND-Markus-Kuhn`. Subversion's `LICENSE` file, which has all three texts, and its `NOTICE` file are in `/usr/local/share/randomcontainers/subversion/licenses/`. The build applies no patches.

serf, APR, SQLite and the other packages from Ubuntu or Alpine keep their own licenses. The SBOM lists them. The default image adds the OpenSSH client (`SSH-OpenSSH AND MIT`); see [randomcontainers/openssh-client](https://github.com/randomcontainers/openssh-client#licenses) for its sources and license files.

The files in this repository are available under the MIT license, see [LICENSE](LICENSE).

## Requesting a tool

To suggest another tool, use the [Request a tool](https://github.com/randomcontainers/.github/issues/new?template=tool-request.yml) form.
