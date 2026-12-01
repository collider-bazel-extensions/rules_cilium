"""Analysis-time tests."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@rules_cilium//:defs.bzl", "cilium_health_check", "cilium_install")
load("@rules_cilium//private:providers.bzl", "CiliumInfo")
load("@rules_cilium//private:versions.bzl", "CILIUM_VERSIONS")

def _has_executable_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    asserts.true(
        env,
        target[DefaultInfo].files_to_run.executable != None,
        "expected target to expose an executable",
    )
    return analysistest.end(env)

_has_executable_test = analysistest.make(_has_executable_impl)

def _reports_version_impl(ctx):
    env = analysistest.begin(ctx)
    info = analysistest.target_under_test(env)[CiliumInfo]
    asserts.equals(env, ctx.attr.version, info.version)
    asserts.equals(env, CILIUM_VERSIONS[ctx.attr.version]["manifest_sha256"], info.manifest_sha256)
    asserts.equals(env, "cilium-{}.yaml".format(ctx.attr.version), info.manifest.basename)
    return analysistest.end(env)

_reports_version_test = analysistest.make(
    _reports_version_impl,
    attrs = {"version": attr.string()},
)

def cilium_install_test_suite(name):
    cilium_install(name = name + "_subject", tags = ["manual"])
    _has_executable_test(name = name + "_executable", target_under_test = ":" + name + "_subject")

    # The bundled version from rules_cilium's own MODULE.bazel.
    _reports_version_test(
        name = name + "_reports_version",
        target_under_test = ":" + name + "_subject",
        version = "1.16.5",
    )
    native.test_suite(name = name, tests = [
        ":" + name + "_executable",
        ":" + name + "_reports_version",
    ])

def cilium_health_check_test_suite(name):
    cilium_health_check(name = name + "_subject", tags = ["manual"])
    _has_executable_test(name = name + "_executable", target_under_test = ":" + name + "_subject")
    native.test_suite(name = name, tests = [":" + name + "_executable"])
