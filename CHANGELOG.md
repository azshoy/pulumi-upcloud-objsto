# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-04-19

### Added

- Initial bridge over [`UpCloudLtd/terraform-provider-objsto`](https://github.com/UpCloudLtd/terraform-provider-objsto) **v0.3.0** (2026-03-18).
- Six typed Pulumi resources:
  - `objsto.Bucket`
  - `objsto.BucketPolicy`
  - `objsto.BucketCors`
  - `objsto.BucketLifecycle`
  - `objsto.BucketVersioning`
  - `objsto.Object`
- Provider config supports `access_key`, `secret_key`, `endpoint`, and `region`; all four can be set via environment variables (`OBJSTO_ACCESS_KEY`, `OBJSTO_SECRET_KEY`, `OBJSTO_ENDPOINT`, `OBJSTO_REGION`).
- Go SDK published at `github.com/azshoy/pulumi-upcloud-objsto/sdk/go/objsto`.
- Cross-platform provider binaries (linux/darwin/windows × amd64/arm64) published via GoReleaser on tag.
- GitHub Actions CI (`master.yml`) and release (`release.yml`) workflows.
- `mise.toml` pins Go 1.24, Pulumi latest, Node 24, Python 3.13, and .NET 9.

[0.1.0]: https://github.com/azshoy/pulumi-upcloud-objsto/releases/tag/v0.1.0
