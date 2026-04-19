# pulumi-upcloud-objsto

Pulumi provider for UpCloud S3-compatible Managed Object Storage, built as a
full bridge over [`UpCloudLtd/terraform-provider-objsto`](https://github.com/UpCloudLtd/terraform-provider-objsto)
**v0.3.0**.

Hosted at `github.com/azshoy/pulumi-upcloud-objsto` with an independent semver
release cadence.

## Why a full bridge

The upstream Terraform provider covers S3-level concerns that no native Pulumi
provider exposes: anonymous public-read bucket policies, CORS, lifecycle rules,
versioning, and object uploads.
The generic dynamic TF bridge works but produces untyped `pulumi.Map` inputs.
A full bridge gives typed Go SDKs and compile-time validation in consuming
Pulumi programs.

## Bridged upstream version

| This provider | Upstream TF provider |
|---|---|
| `v0.1.0` | `UpCloudLtd/terraform-provider-objsto` **v0.3.0** |

## Resources

| Terraform resource | Pulumi token |
|---|---|
| `objsto_bucket` | `objsto.Bucket` |
| `objsto_bucket_policy` | `objsto.BucketPolicy` |
| `objsto_bucket_cors_configuration` | `objsto.BucketCors` |
| `objsto_bucket_lifecycle_configuration` | `objsto.BucketLifecycle` |
| `objsto_bucket_versioning` | `objsto.BucketVersioning` |
| `objsto_object` | `objsto.Object` |

## Repo layout

```
pulumi-upcloud-objsto/
├── .github/workflows/
│   ├── master.yml          # CI: tfgen + build SDKs + unit tests
│   └── release.yml         # on tag: goreleaser publishes provider binaries
├── provider/
│   ├── cmd/pulumi-resource-objsto/main.go
│   ├── cmd/pulumi-tfgen-objsto/main.go
│   ├── pkg/version/version.go
│   ├── resources.go        # bridge mapping (the meat of this repo)
│   └── go.mod
├── sdk/
│   ├── go/objsto/          # generated — do not edit
│   ├── python/
│   ├── nodejs/
│   └── dotnet/
├── examples/go/            # smoke test: create bucket + public policy + CORS
├── Makefile
├── mise.toml
├── .goreleaser.yml
├── CHANGELOG.md
└── README.md
```

## Key dependencies

- `github.com/pulumi/pulumi-terraform-bridge/v3` v3.126.0
- `github.com/azshoy/terraform-provider-objsto` v0.3.0-pulumi.0
  (fork of `UpCloudLtd/terraform-provider-objsto` that exports the provider
  factory from a public `shim` package — required because Go's module system
  blocks importing `internal/` packages across module boundaries)
- `github.com/pulumi/pulumi/sdk/v3`

## Fork prerequisite

Before running `make tfgen` you must create the fork that exports the upstream
provider factory:

```
gh repo fork UpCloudLtd/terraform-provider-objsto --clone --org azshoy
cd terraform-provider-objsto
```

Add `shim/shim.go`:

```go
package shim

import (
    "github.com/hashicorp/terraform-plugin-framework/provider"
    internalprov "github.com/UpCloudLtd/terraform-provider-objsto/internal/provider"
)

func New(version string) func() provider.Provider {
    return internalprov.New(version)
}
```

Then tag and push:

```
git add shim/shim.go && git commit -m "chore: export provider factory via shim package"
git tag v0.3.0-pulumi.0
git push origin HEAD v0.3.0-pulumi.0
```

The `replace` directive in `provider/go.mod` points at this tag.

## Toolchain

`mise.toml` pins the exact runtimes needed by contributors and CI:

| Tool | Version |
|---|---|
| Go | 1.24 |
| Pulumi CLI | latest |
| Node.js | 24 (active LTS) |
| Python | 3.13 |
| .NET | 9 |

Run `mise install` at the repo root to activate them.
`make` then runs under those pinned versions.
`mise run <target>` works identically to `make <target>`.

## Makefile targets

```
make tfgen            # regenerate schema.json from the TF provider
make provider         # build pulumi-resource-objsto binary
make build_sdks       # generate Go/Python/Node/Dotnet SDKs
make install_go_sdk   # install the Go SDK locally
make test             # run example tests (requires a live MOS endpoint)
make test_provider    # run provider unit tests
make lint             # run golangci-lint
make clean            # remove generated files and build artifacts
```

`mise run <target>` delegates to the same Makefile targets.

## Provider configuration

| Pulumi config key | Environment variable | Description |
|---|---|---|
| `access_key` | `OBJSTO_ACCESS_KEY` | MOS admin access key ID |
| `secret_key` | `OBJSTO_SECRET_KEY` | MOS admin secret access key |
| `endpoint` | `OBJSTO_ENDPOINT` | MOS S3 endpoint hostname |
| `region` | `OBJSTO_REGION` | MOS region name |

The provider authenticates to the MOS S3 endpoint, not the UpCloud control-plane
API. Credentials flow from the MOS admin access key created by a companion
`pulumi-upcloud` stack.

## Usage in a downstream Pulumi Go program

```go
import objsto "github.com/azshoy/pulumi-upcloud-objsto/sdk/go/objsto"

prov, err := objsto.NewProvider(ctx, "objsto", &objsto.ProviderArgs{
    AccessKey: adminKey.AccessKeyId,
    SecretKey: adminKey.SecretAccessKey,
    // Filter ManagedObjectStorageEndpointArray by Type=="public" rather than
    // assuming a fixed index.
    Endpoint: mos.Endpoints.Index(pulumi.Int(0)).DomainName(),
    Region:   pulumi.String(region),
})

// Public bucket: anonymous GetObject
_, err = objsto.NewBucketPolicy(ctx, "public-read", &objsto.BucketPolicyArgs{
    Bucket: publicBucket.ID(),
    Policy: pulumi.Sprintf(
        `{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":["*"]},"Action":"s3:GetObject","Resource":"arn:aws:s3:::%s/*"}]}`,
        publicBucket.ID(),
    ),
}, pulumi.Provider(prov))

// CORS
_, err = objsto.NewBucketCors(ctx, "public-cors", &objsto.BucketCorsArgs{
    Bucket: publicBucket.ID(),
    CorsRules: objsto.BucketCorsCorsRuleArray{
        &objsto.BucketCorsCorsRuleArgs{
            AllowedMethods: pulumi.StringArray{pulumi.String("GET"), pulumi.String("HEAD")},
            AllowedOrigins: pulumi.StringArray{pulumi.String("*")},
            AllowedHeaders: pulumi.StringArray{pulumi.String("*")},
            MaxAgeSeconds:  pulumi.IntPtr(3600),
        },
    },
}, pulumi.Provider(prov))
```

Note: `ManagedObjectStoragePolicy` (UpCloud IAM) and `BucketPolicy` (S3
anonymous-access) are orthogonal — keep both in the same stack.

## Release flow

1. Tag `vX.Y.Z` on master.
2. `.github/workflows/release.yml` runs `goreleaser` and publishes provider binaries to GitHub Releases.
3. The Go SDK is consumable directly:
   `go get github.com/azshoy/pulumi-upcloud-objsto/sdk/go/objsto@vX.Y.Z`

## Open items

- Upstream PR to export `New` out of `internal/` — tracks whether the fork can be collapsed.
- `objsto_object`: confirm `source` vs. `content_base64` ergonomics; may need `SchemaInfo` overrides.
- Python/Node/Dotnet SDK publishing to package registries — stubbed in v0.1.0; enable when external consumers appear.
