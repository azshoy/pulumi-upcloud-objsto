// Copyright 2024, azshoy.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package objsto

import (
	// Allow embedding bridge-metadata.json in the provider.
	_ "embed"

	pfbridge "github.com/pulumi/pulumi-terraform-bridge/v3/pkg/pf/tfbridge"
	"github.com/pulumi/pulumi-terraform-bridge/v3/pkg/tfbridge"
	"github.com/pulumi/pulumi-terraform-bridge/v3/pkg/tfbridge/tokens"

	upstream "github.com/UpCloudLtd/terraform-provider-objsto/shim"

	"github.com/azshoy/pulumi-upcloud-objsto/provider/pkg/version"
)

// all of the token components used below.
const (
	// mainPkg is the name of the Pulumi package.
	mainPkg = "objsto"
	// mainMod is the main module for this provider; resources are placed here by default.
	mainMod = "index"
)

//go:embed cmd/pulumi-resource-objsto/bridge-metadata.json
var metadata []byte

// Provider returns additional overlaid schema and metadata associated with the provider.
func Provider() tfbridge.ProviderInfo {
	prov := tfbridge.ProviderInfo{
		// Upstream uses terraform-plugin-framework, so we shim via pfbridge.ShimProvider.
		P: pfbridge.ShimProvider(upstream.New("dev")()),

		Name:              "objsto",
		Version:           version.Version,
		DisplayName:       "UpCloud Object Storage",
		Publisher:         "azshoy",
		LogoURL:           "",
		PluginDownloadURL: "https://github.com/azshoy/pulumi-upcloud-objsto/releases/download/v${VERSION}/",
		Description:       "Pulumi provider for UpCloud S3-compatible Managed Object Storage.",
		// category/cloud helps with categorizing the package in the Pulumi Registry.
		Keywords:     []string{"pulumi", "upcloud", "objsto", "s3", "object-storage", "category/cloud"},
		License:      "Apache-2.0",
		Homepage:     "https://github.com/azshoy/pulumi-upcloud-objsto",
		Repository:   "https://github.com/azshoy/pulumi-upcloud-objsto",
		GitHubOrg:    "UpCloudLtd",
		MetadataInfo: tfbridge.NewProviderMetadata(metadata),

		Config: map[string]*tfbridge.SchemaInfo{
			"access_key": {
				Default: &tfbridge.DefaultInfo{EnvVars: []string{"OBJSTO_ACCESS_KEY"}},
				Secret:  boolRef(true),
			},
			"secret_key": {
				Default: &tfbridge.DefaultInfo{EnvVars: []string{"OBJSTO_SECRET_KEY"}},
				Secret:  boolRef(true),
			},
			"endpoint": {
				Default: &tfbridge.DefaultInfo{EnvVars: []string{"OBJSTO_ENDPOINT"}},
			},
			"region": {
				Default: &tfbridge.DefaultInfo{EnvVars: []string{"OBJSTO_REGION"}},
			},
		},

		// Resources are auto-mapped via MustComputeTokens below.
		// Explicit overrides for Pulumi token names:
		Resources: map[string]*tfbridge.ResourceInfo{
			"objsto_bucket":                         {Tok: tfbridge.MakeResource(mainPkg, mainMod, "Bucket")},
			"objsto_bucket_policy":                  {Tok: tfbridge.MakeResource(mainPkg, mainMod, "BucketPolicy")},
			"objsto_bucket_cors_configuration":      {Tok: tfbridge.MakeResource(mainPkg, mainMod, "BucketCors")},
			"objsto_bucket_lifecycle_configuration": {Tok: tfbridge.MakeResource(mainPkg, mainMod, "BucketLifecycle")},
			"objsto_bucket_versioning":              {Tok: tfbridge.MakeResource(mainPkg, mainMod, "BucketVersioning")},
			"objsto_object":                         {Tok: tfbridge.MakeResource(mainPkg, mainMod, "Object")},
		},

		JavaScript: &tfbridge.JavaScriptInfo{
			PackageName:          "@azshoy/pulumi-objsto",
			RespectSchemaVersion: true,
		},
		Python: &tfbridge.PythonInfo{
			PackageName:          "pulumi_objsto",
			RespectSchemaVersion: true,
			PyProject:            struct{ Enabled bool }{true},
		},
		Golang: &tfbridge.GolangInfo{
			ImportBasePath:                 "github.com/azshoy/pulumi-upcloud-objsto/sdk/go/objsto",
			GenerateResourceContainerTypes: true,
			GenerateExtraInputTypes:        true,
			RespectSchemaVersion:           true,
		},
		CSharp: &tfbridge.CSharpInfo{
			RootNamespace:        "Azshoy",
			RespectSchemaVersion: true,
			PackageReferences: map[string]string{
				"Pulumi": "3.*",
			},
		},
	}

	// MustComputeTokens maps all resources and datasources from the upstream provider into Pulumi.
	// SingleModule places every resource into the main (index) module.
	// The explicit Resources overrides above take precedence for custom token names.
	prov.MustComputeTokens(tokens.SingleModule("objsto_", mainMod,
		tokens.MakeStandard(mainPkg)))

	prov.MustApplyAutoAliases()
	prov.SetAutonaming(255, "-")

	return prov
}

func boolRef(b bool) *bool { return &b }
