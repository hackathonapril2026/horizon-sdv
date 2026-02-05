# Terraform Destroy and Recreate Guide

This guide explains how to fully destroy and recreate the infrastructure.

## KMS Encryption (Optional)

KMS encryption for GKE secrets is now **optional** and **disabled by default**. 

### To Enable KMS Encryption

Add to your `terraform.tfvars`:

```hcl
sdv_enable_kms_encryption = true
```

**Important:** Once enabled and applied, GCP does not allow KMS key rings to be deleted. They are permanent and can only be removed by deleting the entire project.

### To Disable KMS Encryption (Default)

Keep the default or explicitly set in `terraform.tfvars`:

```hcl
sdv_enable_kms_encryption = false
```

With KMS disabled, `terraform destroy` will work without any special handling.

## Destroy Process

### If KMS is Disabled (Default)

Simply run:

```bash
terraform destroy
```

### If KMS is Enabled

You have three options:

With KMS disabled, `terraform destroy` will work without any special handling.

### If KMS is Enabled

Since GCP doesn't allow KMS key ring deletion, you have three options:

#### Option 1: Remove KMS Resources from State Before Destroy

```bash
# Step 1: Remove KMS resources from state (so Terraform doesn't try to delete them)
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_crypto_key_iam_binding.gke_key_binding[0]'
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_crypto_key.gke_secrets_key[0]'
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_key_ring.gke_keyring[0]'

# Step 2: Destroy everything else
terraform destroy
```

The KMS resources will remain in GCP (they can't be deleted anyway). If you recreate with KMS enabled, you'll need to import them back.

#### Option 2: Disable KMS Before Destroy

```bash
# Step 1: Set sdv_enable_kms_encryption = false in terraform.tfvars

# Step 2: Apply to remove KMS from GKE cluster config
terraform apply

# Step 3: Remove KMS resources from state
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_crypto_key_iam_binding.gke_key_binding[0]'
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_crypto_key.gke_secrets_key[0]'
terraform state rm 'module.base.module.sdv_gke_cluster.google_kms_key_ring.gke_keyring[0]'

# Step 4: Destroy
terraform destroy
```

#### Option 3: Delete the Entire Project

```bash
gcloud projects delete YOUR_PROJECT_ID
```

This removes all resources including KMS. Best for dev/test environments.

## Recreate Process

Simply run:

```bash
terraform apply
```

No special staging is required. The configuration has been updated to handle provider bootstrapping automatically.
