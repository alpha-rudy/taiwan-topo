## QUICK-START

```bash
# From the repository root, build the taiwan-topo:latest image with your UID/GID:
./tools/docker-build

# Run any make target directly via the wrapper script:
./tools/docker-make SUITE=taiwan mapsforge

# Or open an interactive shell inside the container:
docker run -it --rm \
    -v "$(pwd):/workspace" \
    -u builder \
    taiwan-topo:latest bash

# Inside container:
make SUITE=taiwan mapsforge
```

## Optional: a second copy on Cloudflare R2

`build.sh` uploads each drop to Dropbox (`rudybox:Apps/share-mapdata/`). When
the build machine's rclone config also has a remote named `rudyr2`, it copies
the same local files to `rudyr2:share-mapdata/` at the same time (daily drops
to `rudyr2:share-mapdata/drops/`), the bucket behind data.rudymap.tw, so new
mirrors can sync from there instead of Dropbox. Without that remote nothing
changes; a failed R2 upload is reported in the log and does not fail the build.
A failed Dropbox upload fails the build once R2 has finished, so R2 can then
hold a newer drop than Dropbox.

Both copies of a file show the same modification time, which the mirrors
compare: the files' times are cut to whole seconds before the upload (Dropbox
keeps no fraction), and after it any file whose time still differs, such as one
that `--checksum` skipped on one side only, takes its Dropbox time on R2 (a
server-side change; on Dropbox it would take a new upload).

`build.sh` takes a lock, so a build that starts while another is running gives
up. `build.sh world`, and `build.sh <region>_suites ...` for the given regions,
remove the previous `build*/` and `install*/` (not the downloaded extracts)
before each region, to keep the disk from filling up.

Setup, once, on the machine whose rclone config holds `rudybox`. The access
key, secret, account ID and bucket name are sent privately; do not commit them.
Open the config file (`rclone config file` prints its path) and add:

```ini
[rudyr2-s3]
type = s3
provider = Cloudflare
access_key_id = <access key>
secret_access_key = <secret>
endpoint = https://<account id>.r2.cloudflarestorage.com
no_check_bucket = true

[rudyr2]
type = alias
remote = rudyr2-s3:<bucket>
```

The token may write this bucket but not create buckets, hence
`no_check_bucket`. Check it with a test file, then remove it:

```bash
echo test | rclone rcat rudyr2:share-mapdata/.write-test
rclone lsl rudyr2:share-mapdata/.write-test
rclone deletefile rudyr2:share-mapdata/.write-test
```
