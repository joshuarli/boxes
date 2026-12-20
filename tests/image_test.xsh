use bundle
use contents
use disk_archive
use support

const PUBLIC_KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFake boxes"

proc put(root: Path, name: Str, text: Str) -> Result[Unit, Error] {
  let file = root / name
  file.parent().mkdir(parents: true)?
  file.write(text)
}

# A root filesystem as a finished image should have it.
proc sealed_root(dir: Path) -> Result[Path, Error] {
  let root = dir / "root"
  put(root, "etc/passwd", "root:x:0:0:root:/root:/bin/sh\njosh:x:1000:1000::/home/josh:/bin/sh\n")?
  put(root, "etc/shadow", "root:*:20000:0:::::\nbin:!::0:::::\njosh:*:20000:0:99999:7:::\n")?
  put(root, "home/josh/.ssh/authorized_keys", PUBLIC_KEY + "\n")?
  put(root, "usr/bin/ssh-keygen", "\0-----BEGIN OPENSSH PRIVATE KEY-----\n")?
  put(root, "usr/share/doc/keys", "a key starts with -----BEGIN OPENSSH PRIVATE KEY----- and ends\n")?
  for empty in ["var/log", "var/lib/dhcpcd", "etc/ssh"] { (root / empty).mkdir(parents: true)? }
  Ok(root)
}

# The private half of a key made for this test, in OpenSSH's armor.
proc private_key(dir: Path) -> Result[Str, Error] {
  let keygen = p".tools/bin/ssh".resolve()?.parent() / "ssh-keygen"
  let file = dir / "made"
  run $keygen -q -t ed25519 -N "" -f $file
  file.read_text()
}

test a_sealed_image_has_no_findings {
  tempdir dir {
    assert contents.findings(sealed_root(dir)?, PUBLIC_KEY)? == []
  }
}

test everything_unique_or_secret_is_found {
  tempdir dir {
    let root = sealed_root(dir)?
    put(root, "etc/machine-id", "0123456789abcdef0123456789abcdef\n")?
    put(root, "etc/ssh/ssh_host_ed25519_key.pub", PUBLIC_KEY)?
    put(root, "etc/shadow", "root:!$6$salt$hash:20000:0:::::\njosh::20000:0:99999:7:::\n")?
    put(root, "home/josh/.ssh/github", private_key(dir)?)?
    put(root, "root/.ssh/authorized_keys", PUBLIC_KEY)?
    put(root, "var/lib/dhcpcd/duid", "00:01")?
    put(root, "var/lib/seedrng/seed.credit", "seed")?
    put(root, "var/lib/tailscale/tailscaled.state", "{}")?
    put(root, "var/log/chrony/measurements.log", "")?
    assert contents.findings(root, PUBLIC_KEY)? == [
      "machine state etc/machine-id",
      "machine state var/lib/seedrng/seed.credit",
      "machine state var/lib/tailscale/tailscaled.state",
      "machine state var/lib/dhcpcd/duid",
      "host key etc/ssh/ssh_host_ed25519_key.pub",
      "log var/log/chrony/measurements.log",
      "password of root in etc/shadow",
      "password of josh in etc/shadow",
      "private key home/josh/.ssh/github",
      "unexpected keys in root/.ssh/authorized_keys",
    ]
  }
}

test another_key_that_may_log_in_is_found {
  tempdir dir {
    let root = sealed_root(dir)?
    put(root, "home/josh/.ssh/authorized_keys", f"{PUBLIC_KEY}\nssh-ed25519 AAAAother other\n")?
    assert contents.findings(root, PUBLIC_KEY)? == ["unexpected keys in home/josh/.ssh/authorized_keys"]
  }
}

test a_deleted_private_key_is_found_across_a_read_boundary {
  tempdir dir {
    let disk = dir / "disk.raw"
    let words = "-----BEGIN OPENSSH PRIVATE KEY-----\n"
    var zeros = b"\0"
    while zeros.len() < 4194304 { zeros = bytes.concat([zeros, zeros]) }
    disk.write(bytes.concat([zeros.slice(20), bytes.from_text(private_key(dir)?), bytes.from_text(words)]))?
    assert disk_archive.private_key_offsets(disk)? == [4194304 - 20]
  }
}

test the_finishing_script_takes_exactly_one_public_key {
  let script = disk_archive.finishing_script("key='@AUTHORIZED_KEY@'\n", PUBLIC_KEY + "\n")?
  assert script == f"key='{PUBLIC_KEY}'\n"
  assert disk_archive.finishing_script("key='@AUTHORIZED_KEY@'\n", "ssh-ed25519 AAAA it's") is Err(_)
  assert disk_archive.finishing_script("key='@AUTHORIZED_KEY@'\n", f"{PUBLIC_KEY}\n{PUBLIC_KEY}\n") is Err(_)
  assert disk_archive.finishing_script("no place for it\n", PUBLIC_KEY) is Err(_)
}

test the_committed_lock_names_one_installer_image {
  assert disk_archive.installer_digest(p"image/packages.lock".read_text()?)?.count_chars() == 64
}

# An image's directory, made the way the build makes it.
proc packed_image(dir: Path) -> Result[Path, Error] {
  let image = dir / "image"
  image.mkdir()?
  let disk = dir / disk_archive.DISK
  run truncate -s 1G $disk
  let disk_sha256 = hash.digest_file(disk, "sha256")?.hex()
  disk_archive.pack(dir, image / disk_archive.ARCHIVE)?
  let archive_sha256 = hash.digest_file(image / disk_archive.ARCHIVE, "sha256")?.hex()
  let manifest = disk_archive.Manifest(arch: "x86_64", boxes: "", usr: "", iso_sha256: "", lock_sha256: "", finish_sha256: "", disk_bytes: 1073741824, disk_sha256:, archive_sha256:)
  (image / disk_archive.MANIFEST).write(json.encode(manifest)?)?
  disk.remove()?
  Ok(image)
}

test an_archive_has_the_import_format_and_unpacks_to_the_same_disk {
  if disk_archive.gnu_tar() is Err(_) { test.skip("images are packed with GNU tar, which is not here") }
  tempdir dir {
    let image = packed_image(dir)?
    let header = dir / "header"
    run sh -c "gzip -dc \"$1\" 2>/dev/null | head -c 512 >\"$2\"" sh (image / disk_archive.ARCHIVE) $header
    assert header.read_bytes()?.slice(0, length: 9) == b"disk.raw\0"
    assert header.read_bytes()?.slice(257, length: 8) == b"ustar  \0"
    assert disk_archive.unpack(image, dir)? == dir / "disk.raw"
  }
}

test an_archive_that_differs_from_its_manifest_is_refused {
  if disk_archive.gnu_tar() is Err(_) { test.skip("images are packed with GNU tar, which is not here") }
  tempdir dir {
    let image = packed_image(dir)?
    let archive = image / disk_archive.ARCHIVE
    archive.write(bytes.concat([archive.read_bytes()?, b"\0"]))?
    assert disk_archive.unpack(image, dir) is Err(_)
    assert !(dir / "disk.raw").exists()?
  }
}

test a_disk_that_is_not_whole_gibibytes_is_refused {
  tempdir dir {
    let disk = dir / "disk.raw"
    run truncate -s 1025M $disk
    assert disk_archive.importable_size(disk) is Err(_)
  }
}

test the_bundle_holds_a_boxes_that_runs_elsewhere {
  if disk_archive.gnu_tar() is Err(_) { test.skip("images are packed with GNU tar, which is not here") }
  tempdir dir {
    let commit = bundle.pack(fs.cwd()?, dir)?
    assert commit.count_chars() == 40
    let elsewhere = dir / "root"
    elsewhere.mkdir()?
    run tar -x -f (dir / bundle.BUNDLE) -C $elsewhere
    let data = support.data_directory(dir)?
    let home = elsewhere / "opt/boxes"
    let made = support.boxes_of(home, data, ["new", "box", "--template", "native"])?
    assert made.code == 0
    assert "git version" in support.boxes_of(home, data, ["exec", "box", "--", (home / ".tools/bin/git").display(), "--version"])?.stdout
    assert support.boxes_of(home, data, ["rm", "box"])?.code == 0
    assert "/var/lib/boxes" in (elsewhere / "usr/local/bin/boxes").read_text()?
  }
}
