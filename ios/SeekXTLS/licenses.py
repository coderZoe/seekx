"""生成 Rust 库的许可证原文（app 的开源许可页用）：按 iPhone 正式版实际编进去的库（不含只在编译时用的过程宏），
从每个库自己的源码里取许可证文件，加上 Rust 标准库。同一份全文只放一次。用法：licenses.py 输出文件"""
import hashlib
import json
import os
import subprocess
import sys

CARGO = os.environ.get("CARGO", os.path.expanduser("~/.cargo/bin/cargo"))
# 和 cargo 放在一起的 rustc
RUSTC = os.path.join(os.path.dirname(CARGO), "rustc")
TARGET = "aarch64-apple-ios"
LICENSE_PREFIXES = ("license", "licence", "copying", "copyright", "notice", "unicode")


def run(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout


def bundled_crates():
    """编进 iPhone 正式版的库：名字、版本"""
    tree = run(CARGO, "tree", "--locked", "--target", TARGET, "-e", "normal,no-proc-macro", "--prefix", "none", "--format", "{p}")
    crates = set()
    for line in tree.splitlines():
        parts = line.replace(" (*)", "").split()
        if len(parts) >= 2:
            crates.add((parts[0], parts[1].lstrip("v")))
    return crates


def license_files(directory):
    """库的源码目录里的许可证文件，按文件名排序"""
    names = sorted(name for name in os.listdir(directory) if name.lower().startswith(LICENSE_PREFIXES) and os.path.isfile(os.path.join(directory, name)))
    return [os.path.join(directory, name) for name in names]


def main(output):
    metadata = json.loads(run(CARGO, "metadata", "--locked", "--format-version", "1", "--filter-platform", TARGET))
    packages = {(p["name"], p["version"]): p for p in metadata["packages"]}
    ours = {p["name"] for p in metadata["packages"] if p["source"] is None}
    entries = []
    for name, version in sorted(bundled_crates()):
        if name in ours:
            continue
        package = packages[(name, version)]
        entries.append({
            "title": f"{name} {version}",
            "license": package.get("license") or package.get("license_file") or "",
            "repository": package.get("repository"),
            "files": license_files(os.path.dirname(package["manifest_path"])),
        })
    # 包里没带许可证文件的，用同一个仓库里别的库带的那份
    for entry in entries:
        if not entry["files"]:
            shared = [other for other in entries if other["repository"] and other["repository"] == entry["repository"] and other["files"]]
            if not shared:
                sys.exit(f"{entry['title']} 没有许可证文件，同一个仓库里也找不到")
            entry["files"] = shared[0]["files"]
            entry["note"] = f"包里没带许可证文件，和同一个仓库的 {shared[0]['title']} 用同一份"
    sysroot = run(RUSTC, "--print", "sysroot").strip()
    rust_version = run(RUSTC, "--version").split()[1]
    rust_licenses = os.path.join(sysroot, "share", "doc", "rust", "licenses")
    entries.insert(0, {
        "title": f"Rust 标准库 {rust_version}",
        "license": "MIT OR Apache-2.0",
        "files": [os.path.join(rust_licenses, "MIT.txt"), os.path.join(rust_licenses, "Apache-2.0.txt")],
        "note": "Copyright The Rust Project Developers",
    })

    printed = {}
    out = [f"免代理直连用的 Rust 库（ios/SeekXTLS），按 {TARGET} 正式版实际编进去的列出，共 {len(entries)} 个。每个库写名字、版本、许可证，后面是它自带的许可证原文；同样的全文只放一次。", ""]
    for entry in entries:
        out.append("=" * 8)
        out.append(entry["title"])
        out.append(f"许可证：{entry['license']}")
        if entry.get("note"):
            out.append(entry["note"])
        out.append("=" * 8)
        for path in entry["files"]:
            text = open(path, encoding="utf-8", errors="replace").read().strip()
            digest = hashlib.sha256(text.encode()).hexdigest()
            label = os.path.basename(path)
            if digest in printed:
                out.append(f"{label}：和上面 {printed[digest]} 的相同")
                continue
            printed[digest] = f"{entry['title']} 的 {label}"
            out.append(label)
            out.append("")
            out.append(text)
            out.append("")
    with open(output, "w", encoding="utf-8") as file:
        file.write("\n".join(out).rstrip() + "\n")


main(sys.argv[1])
