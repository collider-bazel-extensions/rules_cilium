"""Per-version hub repo: emits one cilium_toolchain per platform, gated on
target_compatible_with. A bundled version's manifest lives in the source
tree at //private/manifests/cilium-<ver>.yaml. A consumer-supplied manifest
is copied into the hub after its sha256 is checked, so the toolchain only
ever sees the bytes that were verified.
"""

load(":versions.bzl", "CILIUM_VERSIONS", "PLATFORMS")

_HUB_BUILD_TMPL = """\
load("@rules_cilium//toolchain:toolchain.bzl", "cilium_toolchain")

package(default_visibility = ["//visibility:public"])

{exports}{toolchains}
"""

_HUB_TC_TMPL = """\
cilium_toolchain(
    name = "{plat}_impl",
    version = "{version}",
    manifest = "{manifest}",
    manifest_sha256 = "{manifest_sha256}",
)

toolchain(
    name = "{plat}",
    toolchain_type = "@rules_cilium//toolchain:cilium",
    target_compatible_with = {compat},
    toolchain = ":{plat}_impl",
)
"""

def _supplied_manifest(rctx):
    """Copy the consumer's manifest into the hub, checking its sha256."""
    out = "cilium-{}.yaml".format(rctx.attr.version)
    src = rctx.path(rctx.attr.manifest)

    # download() over file:// is the repository API that hashes a file.
    got = rctx.download(url = "file://" + str(src), output = out).sha256
    want = rctx.attr.manifest_sha256.lower()
    if got != want:
        fail(("rules_cilium: {} has sha256 {}, but cilium.version(version = \"{}\") " +
              "sets manifest_sha256 = \"{}\".").format(
            rctx.attr.manifest,
            got,
            rctx.attr.version,
            rctx.attr.manifest_sha256,
        ))
    return ":" + out, want

def _hub_repo_impl(rctx):
    version = rctx.attr.version
    rctx.file("WORKSPACE", "workspace(name = \"{}\")\n".format(rctx.name))

    exports = ""
    if rctx.attr.manifest:
        manifest, manifest_sha = _supplied_manifest(rctx)
        exports = "exports_files([\"{}\"])\n\n".format(manifest[1:])
    elif version in CILIUM_VERSIONS:
        manifest = "@rules_cilium//private/manifests:cilium-{}.yaml".format(version)
        manifest_sha = CILIUM_VERSIONS[version]["manifest_sha256"]
    else:
        fail("rules_cilium: unknown version '{}' and no manifest. Known: {}".format(
            version,
            sorted(CILIUM_VERSIONS.keys()),
        ))

    chunks = []
    for plat, compat in PLATFORMS.items():
        chunks.append(_HUB_TC_TMPL.format(
            plat = plat,
            version = version,
            manifest = manifest,
            manifest_sha256 = manifest_sha,
            compat = repr(compat),
        ))
    rctx.file("BUILD.bazel", _HUB_BUILD_TMPL.format(
        exports = exports,
        toolchains = "\n".join(chunks),
    ))

_cilium_hub_repository = repository_rule(
    implementation = _hub_repo_impl,
    attrs = {
        "version": attr.string(mandatory = True),
        "manifest": attr.label(allow_single_file = True),
        "manifest_sha256": attr.string(),
    },
)

def cilium_version_repository(name, version, manifest = None, manifest_sha256 = ""):
    """Materialize the hub repo for one Cilium version.

    Args:
        name: Repo name.
        version: Cilium version.
        manifest: Optional label of a rendered manifest for `version`; when
            unset, `version` must be in CILIUM_VERSIONS.
        manifest_sha256: sha256 of `manifest`; required with it.
    """
    if not manifest and version not in CILIUM_VERSIONS:
        fail("rules_cilium: unknown version '{}' and no manifest. Known: {}".format(
            version,
            sorted(CILIUM_VERSIONS.keys()),
        ))
    _cilium_hub_repository(
        name = name,
        version = version,
        manifest = manifest,
        manifest_sha256 = manifest_sha256,
    )
