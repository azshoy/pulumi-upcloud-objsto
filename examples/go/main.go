// Smoke test: creates one UpCloud MOS bucket, applies a public-read BucketPolicy,
// and configures a CORS rule.
//
// Run manually against a throwaway UpCloud MOS instance:
//
//	export OBJSTO_ACCESS_KEY=<mos-admin-access-key-id>
//	export OBJSTO_SECRET_KEY=<mos-admin-secret-access-key>
//	export OBJSTO_ENDPOINT=<mos-s3-endpoint-hostname>   # e.g. eu-central-1.storage.upcloud.com
//	export OBJSTO_REGION=<region>                        # e.g. eu-central-1
//	pulumi up
//
// Credentials come from the UpCloud MOS admin access key created in the same
// (or a companion) Pulumi stack via pulumi-upcloud's ManagedObjectStorageUser
// resource. The objsto provider authenticates to the MOS S3 endpoint, not the
// UpCloud API.
package main

import (
	"os"

	"github.com/pulumi/pulumi/sdk/v3/go/pulumi"

	objsto "github.com/azshoy/pulumi-upcloud-objsto/sdk/go/objsto"
)

func main() {
	pulumi.Run(func(ctx *pulumi.Context) error {
		// Configure the provider from environment variables.
		// In a real stack the access/secret keys come from a ManagedObjectStorageUser
		// access key resource output; here we read them from env for simplicity.
		prov, err := objsto.NewProvider(ctx, "objsto", &objsto.ProviderArgs{
			AccessKey: pulumi.String(mustEnv("OBJSTO_ACCESS_KEY")),
			SecretKey: pulumi.String(mustEnv("OBJSTO_SECRET_KEY")),
			Endpoint:  pulumi.String(mustEnv("OBJSTO_ENDPOINT")),
			Region:    pulumi.String(mustEnv("OBJSTO_REGION")),
		})
		if err != nil {
			return err
		}

		// Create a bucket.
		bucket, err := objsto.NewBucket(ctx, "smoke-test-bucket", &objsto.BucketArgs{}, pulumi.Provider(prov))
		if err != nil {
			return err
		}

		// Apply a public-read bucket policy (anonymous s3:GetObject on all objects).
		_, err = objsto.NewBucketPolicy(ctx, "public-read", &objsto.BucketPolicyArgs{
			Bucket: bucket.ID(),
			Policy: bucket.ID().ApplyT(func(name string) string {
				return `{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {"AWS": ["*"]},
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::` + name + `/*"
    }
  ]
}`
			}).(pulumi.StringOutput),
		}, pulumi.Provider(prov))
		if err != nil {
			return err
		}

		// Add a CORS rule allowing GET/HEAD from any origin.
		_, err = objsto.NewBucketCors(ctx, "public-cors", &objsto.BucketCorsArgs{
			Bucket: bucket.ID(),
			CorsRules: objsto.BucketCorsCorsRuleArray{
				&objsto.BucketCorsCorsRuleArgs{
					AllowedMethods: pulumi.StringArray{
						pulumi.String("GET"),
						pulumi.String("HEAD"),
					},
					AllowedOrigins: pulumi.StringArray{pulumi.String("*")},
					AllowedHeaders: pulumi.StringArray{pulumi.String("*")},
					MaxAgeSeconds:  pulumi.Int(3600),
				},
			},
		}, pulumi.Provider(prov))
		if err != nil {
			return err
		}

		ctx.Export("bucketName", bucket.ID())
		return nil
	})
}

func mustEnv(key string) string {
	v := os.Getenv(key)
	if v == "" {
		panic("required environment variable not set: " + key)
	}
	return v
}
