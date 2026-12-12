# github-actions-hacks

Small, measured tweaks that make GitHub-hosted Linux runners faster, in one step:

```yaml
steps:
  - uses: lockyer-labs/github-actions-hacks@v0.6.0
  - uses: actions/checkout@v7
  ...
```

That applies [`nodiscard`](#nodiscard), [`sysctl`](#sysctl), [`git`](#git), [`apt`](#apt) and [`docker`](#docker) with their defaults.
Each hack is also its own action, if you only want some of them. Put it before `actions/checkout`, so the
checkout gets the `git` hack.

GitHub's runners are thrown away after every job, so several defaults that protect long-lived servers
only cost time there. These hacks turn them off. They came out of the
[runnersbench](https://runnersbench.com/) benchmarks of GitHub Actions runner providers.

| Hack | What it speeds up | Best gain measured |
| --- | --- | --- |
| [`nodiscard`](#nodiscard) | Deleting files: `rm -rf node_modules`, cleaning build output, `docker system prune` | 10.4× |
| [`sysctl`](#sysctl) | Large writes and temporary files: unpacking caches, build artifacts, test fixtures | 7.0× |
| [`git`](#git) | Checking out large repositories with `actions/checkout` | 1.9× |
| [`docker`](#docker) | Docker builds with `chown -R` or `chmod -R` layers, and optionally all Docker pulls, builds and prunes | 4.9× `chown -R` layers, 2.2× builds with the RAM disk |
| [`apt`](#apt) | `apt-get update` | 2.2× |

They need `sudo`, so they work on GitHub-hosted Ubuntu runners and on self-hosted Linux runners where the
runner user has passwordless `sudo`. On macOS and Windows they do nothing and print a notice.

## All in one

```yaml
- uses: lockyer-labs/github-actions-hacks@v0.6.0
  with:
    docker-ram-disk: true
```

Runs `nodiscard`, then `sysctl`, then `git`, then `apt`, then `docker`. Each input is the same as the matching hack's, with the hack's
name in front.

| Input | Default | Description |
| --- | --- | --- |
| `nodiscard` | `true` | Run [`nodiscard`](#nodiscard) |
| `nodiscard-mounts` | `/` | Its `mounts` input |
| `sysctl` | `true` | Run [`sysctl`](#sysctl) |
| `sysctl-dirty-background-ratio` | `50` | Its `dirty-background-ratio` input |
| `sysctl-dirty-ratio` | `80` | Its `dirty-ratio` input |
| `sysctl-dirty-expire-seconds` | `600` | Its `dirty-expire-seconds` input |
| `sysctl-dirty-writeback-seconds` | `600` | Its `dirty-writeback-seconds` input |
| `git` | `true` | Run [`git`](#git) |
| `git-checkout-workers` | `0` | Its `workers` input |
| `apt` | `true` | Run [`apt`](#apt) |
| `apt-ubuntu-sources-only` | `false` | Its `ubuntu-sources-only` input |
| `apt-update` | `false` | Its `update` input |
| `docker` | `true` | Run [`docker`](#docker) |
| `docker-ram-disk` | `false` | Its `ram-disk` input. Turn it on if the runner has enough memory |
| `docker-ram-disk-size` | `8g` | Its `ram-disk-size` input |
| `docker-metacopy` | `true` | Its `metacopy` input |

| Output | Description |
| --- | --- |
| `docker-data-root` | Docker's data directory after the action ran |

## Where your job runs matters

The same `ubuntu-24.04` label lands on Azure VMs with an AMD EPYC 7763, 9V74 or 9V45, or an Intel Xeon
8573C, or on AWS `m8id.xlarge` VMs with an Intel Xeon 6975P-C. `ubuntu-24.04-arm` runs on Azure Cobalt 100
or Cobalt 200. On Azure the job's disk is a network disk; on AWS, what the job writes goes to a local NVMe
drive. That is why some hacks help a lot on one and not at all on the other.

## nodiscard

GitHub mounts the root filesystem with `discard`, so every file deletion immediately sends a TRIM request
to the disk. Azure's network disks handle that slowly. A runner never needs TRIM, because it is deleted
after the job.

```yaml
- uses: lockyer-labs/github-actions-hacks/nodiscard@v0.6.0
```

| Input | Default | Description |
| --- | --- | --- |
| `mounts` | `/` | Space-separated mount points to remount without discard |

Deleting 100,000 files of 8 KB, then `sync`, on the same VM with discard on and off
([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48693499792)):

| Machines | With discard | Without discard | Speedup |
| --- | --- | --- | --- |
| AWS x64 | 0.9 s | 0.9 s | 1.0× |
| Azure x64 | 13.2 s | 1.3 s | 10.4× |
| Azure arm64 | 9.5 s | 1.1 s | 9.1× |

On Azure it also cut `docker system prune` from 6–14 s to 2–3.5 s. It doesn't change how fast files are
written, so builds and test runs that delete little see no difference.

## sysctl

Linux buffers file writes in RAM and flushes them to disk in the background. By default, Ubuntu starts
flushing once dirty pages reach 10% of memory (~1.5 GB on a 16 GB runner), throttles writing processes at
20% (~3 GB), and forces out any dirty page older than 30 seconds. Those limits protect long-lived servers
against power loss, not throwaway runners.

This action raises the dirty-page writeback limits via `sysctl` so large writes stay in memory and spill to
disk only if the job needs the RAM for something else — like a RAM disk that cannot OOM. Files written and
deleted during a job often never hit the disk at all.

```yaml
- uses: lockyer-labs/github-actions-hacks/sysctl@v0.6.0
```

| Input | Default | Description |
| --- | --- | --- |
| `dirty-background-ratio` | `50` | Percentage of memory that can be dirty before background writeback starts (`vm.dirty_background_ratio`) |
| `dirty-ratio` | `80` | Percentage of memory that can be dirty before writing processes are throttled (`vm.dirty_ratio`) |
| `dirty-expire-seconds` | `600` | Seconds before dirty pages are old enough to be written to disk (`vm.dirty_expire_centisecs`) |
| `dirty-writeback-seconds` | `600` | Seconds between kernel writeback wake-ups (`vm.dirty_writeback_centisecs`) |

Writing 3 GB across 3,000 files of 1 MB and deleting them, on the same VM with `nodiscard` already on
([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48948881852)):

| Machines | Default | `sysctl` | Speedup | Disk written |
| --- | --- | --- | --- | --- |
| AWS x64 | 4.3 s | 0.79 s | 5.4× | 934 MB → 0 MB |
| Azure x64 | 5.0 s | 0.89 s | 5.7× | 1,104 MB → 0 MB |
| Azure arm64 | 5.2 s | 0.75 s | 7.0× | 1,541 MB → 0 MB |

On a paced 2 GB write over 40 s, disk writes dropped from 1.5–1.8 GB to 0.5 MB. Small builds that write less
than 1.5 GB (such as compiling Redis) already fit in the default dirty budget and see little difference.
Programs that call `fsync()` explicitly still flush to disk as usual.

## git

git writes a checkout's files one at a time by default. With parallel checkout it uses several worker
processes, which suits both the many-CPU runners and Azure's network disks. This action turns it on in
git's system-wide config, so `actions/checkout` and every other git command later in the job use it.

```yaml
- uses: lockyer-labs/github-actions-hacks/git@v0.6.0
- uses: actions/checkout@v7
```

| Input | Default | Description |
| --- | --- | --- |
| `workers` | `0` | Number of parallel checkout workers. `0` means one per CPU |

It has to run before `actions/checkout`. git only uses the workers when a checkout writes at least 100
files, so small repositories are unaffected.

Time to write a checkout's files on 4-CPU runners, with the page cache cleared each time
([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48788688870)):

| Machines | Linux kernel, 97k files: default | `git` | Firefox, 495k files: default | `git` |
| --- | --- | --- | --- | --- |
| AWS x64 | 6.1–6.2 s | 3.3–3.5 s (1.9×) | 21.4–21.7 s | 19.6–20.0 s (1.1×) |
| Azure x64 | 6.8–9.3 s | 4.0–5.3 s (1.8×) | 27.7–34.4 s | 20.7–29.4 s (1.4×) |
| Azure arm64 | 5.7–7.3 s | 3.2–4.8 s (1.6×) | 22.0–31.2 s | 17.5–21.0 s (1.4×) |

For a repository like Next.js, with 37k files, it saves 0.2–0.4 s.

## docker

Restarts Docker once with up to two changes:

- **Overlay `metacopy`**, on by default. Without it, a layer that changes a file's owner or permissions,
  such as `RUN chown -R app:app /app`, copies every file it touches. With it, only their metadata is copied.
- **A RAM disk for Docker's data**, off by default. Image layers are unpacked and written to memory
  instead of the slow disk. The RAM disk only uses memory for what is stored in it, up to `ram-disk-size`,
  but that memory is taken from the job.

```yaml
- uses: lockyer-labs/github-actions-hacks/docker@v0.6.0
```

**Turn on the RAM disk if the runner has enough memory** for your images and build layers on top of
what the job itself uses. GitHub's standard Linux runners have 16 GB. If your images and layers fit in a
few GB, it is the bigger win of the two:

```yaml
- uses: lockyer-labs/github-actions-hacks/docker@v0.6.0
  with:
    ram-disk: true
    ram-disk-size: 8g
```

| Input | Default | Description |
| --- | --- | --- |
| `ram-disk` | `false` | Move Docker's data directory to a RAM disk at `/mnt/docker-ram`. Turn it on if the runner has enough memory |
| `ram-disk-size` | `8g` | Largest size the RAM disk can grow to, as accepted by `tmpfs`, such as `8g` or `50%` |
| `metacopy` | `true` | Turn on overlayfs metacopy |

| Output | Description |
| --- | --- |
| `data-root` | Docker's data directory after the action ran |

Pulling `node:24`, building an image that writes and deletes about 100,000 files, and pruning, on the
same VM, with the RAM disk off and on ([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48711468384)):

| Machines | Pull | Build | Prune |
| --- | --- | --- | --- |
| AWS x64 | 9.5 → 9.2 s | 13.8 → 6.3 s | 1.2 → 0.57 s |
| Azure x64 | 18.4 → 9.3 s | 19.6 → 12.9 s | 14.2 → 1.2 s |
| Azure arm64 | 16.1 → 10.0 s | 16.3 → 11.7 s | 5.7 → 0.83 s |

A layer that runs `chown -R` and `chmod -R` over `node:24`'s files, with metacopy off and on
([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48713903067)):

| Machines | Metacopy off | Metacopy on | Speedup |
| --- | --- | --- | --- |
| AWS x64 | 8.5 s | 2.4 s | 3.5× |
| Azure x64 | 12.1–13.2 s | 3.1–5.0 s | 2.5–4.3× |
| Azure arm64 | 11.3–17.1 s | 3.3–3.5 s | 3.5–4.9× |

Limitations:

- Run it before anything uses Docker. Images that were already pulled stay in the old data directory,
  and containers that were already running are stopped.
- With the RAM disk on, the job and Docker share the runner's memory. If they run out, the job fails or
  the runner is killed, so leave it off unless your images and build layers fit with room to spare.
- `services:` containers start before any step runs, so they use the old settings and are stopped when
  Docker restarts. Start databases and other services in a later step instead.
- The kernel documentation warns against metacopy with untrusted layers. On a runner that is thrown
  away after the job, that only affects the job itself, but don't use it on long-lived self-hosted runners
  that build untrusted images.

## apt

`apt-get update` downloads package descriptions in other languages, diffs to patch older package lists,
AppStream metadata for software centres and the index behind `command-not-found`. A CI job uses none of
them. This action tells apt to skip them, for every `apt-get update` later in the job.

```yaml
- uses: lockyer-labs/github-actions-hacks/apt@v0.6.0
```

| Input | Default | Description |
| --- | --- | --- |
| `ubuntu-sources-only` | `false` | Also turn off every package source except Ubuntu's own, such as Microsoft's. Only use it if the job doesn't install packages from them |
| `update` | `false` | Run `apt-get update` once the settings are in place |

The settings go in `/etc/apt/apt.conf.d/99github-actions-hacks`. Turned-off sources are moved to
`/etc/apt/sources.list.d.disabled`.

`apt-get update` from an empty package list, on the same VM
([run](https://github.com/lockyer-labs/runnersbench/actions/runs/48694236237)):

| Machines | Default | `apt` | `apt` with `ubuntu-sources-only` |
| --- | --- | --- | --- |
| AWS x64 | 8.2–10.2 s | 5.5 s | 4.3 s (2.2×) |
| Azure x64 | 6.7–8.7 s | 5.6–6.9 s | 4.4–5.3 s (1.6×) |
| Azure arm64 | 10.4–14.0 s | 8.5–11.6 s | 8.3–8.9 s (1.4×) |

The package lists apt keeps take 136 MB instead of 216 MB.

## How these were measured

Each number compares the setting on and off within the same job, on the same VM, alternating which runs
first between jobs, because which machine a job lands on matters more than any of these settings.
The probes ran on GitHub-hosted `ubuntu-24.04` and `ubuntu-24.04-arm` runners in December 2026.

## License

MIT
