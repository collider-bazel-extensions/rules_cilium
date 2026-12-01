"""Bzlmod extension. Same shape as rules_capsule / rules_certmanager."""

load("//private:repositories.bzl", "cilium_version_repository")
load("//private:versions.bzl", "CILIUM_VERSIONS")

_version_tag = tag_class(attrs = {
    "name": attr.string(default = "cilium"),
    "version": attr.string(mandatory = True),
    "manifest": attr.label(
        allow_single_file = [".yaml", ".yml"],
        doc = "A rendered Cilium install manifest for `version`, for a " +
              "version rules_cilium does not bundle (or to replace the " +
              "bundled render). Requires `manifest_sha256`.",
    ),
    "manifest_sha256": attr.string(
        doc = "sha256 of `manifest`, checked when the repo is fetched.",
    ),
})

def _spec(tag):
    return struct(
        version = tag.version,
        manifest = tag.manifest,
        manifest_sha256 = tag.manifest_sha256,
    )

def _describe(spec):
    if spec.manifest:
        return "{} ({})".format(spec.version, spec.manifest)
    return spec.version

def _versions_by_name(mod):
    """{repo name: spec} from one module's tags; conflicting specs fail."""
    out = {}
    for tag in mod.tags.version:
        spec = _spec(tag)
        if tag.name in out and out[tag.name] != spec:
            fail("rules_cilium: module {} sets cilium.version(name = \"{}\") to both {} and {}; set one.".format(
                mod.name,
                tag.name,
                _describe(out[tag.name]),
                _describe(spec),
            ))
        out[tag.name] = spec
    return out

def _check(spec):
    if spec.manifest and not spec.manifest_sha256:
        fail("rules_cilium: cilium.version(version = \"{}\", manifest = \"{}\") needs manifest_sha256.".format(
            spec.version,
            spec.manifest,
        ))
    if spec.manifest_sha256 and not spec.manifest:
        fail("rules_cilium: cilium.version(version = \"{}\") sets manifest_sha256 without manifest.".format(
            spec.version,
        ))
    if not spec.manifest and spec.version not in CILIUM_VERSIONS:
        fail(("rules_cilium: cilium.version(version = \"{}\") is not supported. Supported: {}. " +
              "For another version, supply its rendered manifest with manifest and manifest_sha256.").format(
            spec.version,
            ", ".join(sorted(CILIUM_VERSIONS.keys())),
        ))

def _impl(mctx):
    # The extension runs once for the whole build and sees every module's
    # tags, but the repos it creates are global, so each name is created
    # once. rules_cilium's own MODULE.bazel imports `@cilium` and registers
    # its toolchain for every consumer, so its own tags always apply (a root
    # without cilium.version() used to fail: `does not generate repository
    # "cilium"`); the root module's tags override them by name and may add
    # names. Other modules' tags are ignored.
    repos = {}
    for mod in mctx.modules:
        if mod.name == "rules_cilium" and not mod.is_root:
            repos.update(_versions_by_name(mod))
    for mod in mctx.modules:
        if mod.is_root:
            repos.update(_versions_by_name(mod))
    for name, spec in repos.items():
        _check(spec)
        cilium_version_repository(
            name = name,
            version = spec.version,
            manifest = spec.manifest,
            manifest_sha256 = spec.manifest_sha256,
        )

cilium = module_extension(
    implementation = _impl,
    tag_classes = {"version": _version_tag},
)
