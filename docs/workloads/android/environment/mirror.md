# Mirror Jenkins Pipelines Documentation

## Overview

This document provides comprehensive documentation for the AOSP Mirror Jenkins pipelines located in `/acn-horizon-sdv/workloads/android/pipelines/environment/mirror`. These pipelines manage the lifecycle of NFS-based mirror infrastructure in Google Cloud Platform (GCP) for Android Open Source Project (AOSP) development.

## Table of Contents

- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Pipelines](#pipelines)
  - [1. Docker Image Template](#1-docker-image-template)
  - [2. Create Mirror Infrastructure](#2-create-mirror-infrastructure)
  - [3. Sync Mirror](#3-sync-mirror)
  - [4. Delete Mirror](#4-delete-mirror)
- [Directory Structure](#directory-structure)
- [Common Configurations](#common-configurations)
- [Utilities](#utilities)
- [Terraform Infrastructure](#terraform-infrastructure)

---

## Architecture

The Mirror pipelines provide an automated infrastructure for managing AOSP mirrors using:
- **Google Cloud Filestore**: NFS-based persistent storage for mirrors
- **Kubernetes**: Container orchestration for build pods
- **Terraform**: Infrastructure as Code (IaC) for resource provisioning
- **Buildkit**: Docker image building without Docker-in-Docker privileges

### Key Components

- **Persistent Volume Claim (PVC)**: Provides NFS storage mounted to build pods
- **Mirror Root Directory**: Central location where all mirrors are stored
- **Service Account**: `TERRAFORM_WORKLOADS_SERVICE_ACCOUNT` for GCP authentication
- **Build Containers**: Specialized Docker images for mirror operations

---

## Prerequisites

Before running any mirror pipeline:

1. **Required Environment Variables** (configured at Jenkins level):
   - `CLOUD_PROJECT`: GCP project ID
   - `CLOUD_REGION`: GCP region (e.g., us-central1)
   - `CLOUD_ZONE`: GCP zone (e.g., us-central1-a)
   - `CLOUD_BACKEND_BUCKET`: Terraform state backend bucket
   - `TERRAFORM_WORKLOADS_SERVICE_ACCOUNT`: K8s service account for GCP operations
   - `AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME`: PVC name for Filestore
   - `AOSP_MIRROR_PRESET_FILESTORE_PVC_MOUNT_PATH_IN_CONTAINER`: Mount path in container
   - `AOSP_MIRROR_PRESET_MIRROR_ROOT_SUBDIR_NAME`: Root subdirectory name for mirrors
   - `AOSP_MIRROR_PRESET_NETWORK_NAME`: GCP VPC network name
   - `AOSP_MIRROR_PRESET_SUBNETWORK_NAME`: GCP subnet name
   - `AOSP_MIRROR_WORKLOADS_ENV_IMAGE_NAME`: Docker image repository name

2. **Permissions**:
   - Admin role required for infrastructure creation/deletion
   - Developer role required for sync operations

3. **Initial Setup**:
   - Run Docker Image Template pipeline first to build required container image
   - Run Create Mirror Infrastructure before any sync operations

---

## Pipelines

### 1. Docker Image Template

**Location**: `docker_image_template/Jenkinsfile`

**Purpose**: Builds the Docker image used as the environment for all mirror operations using Buildkit.

#### Parameters

| Parameter | Required | Default | Description |
|-----------|----------|---------|-------------|
| `IMAGE_TAG` | Yes | - | Tag for the Docker image to build |
| `BUILDKIT_RELEASE_TAG` | Yes | - | Buildkit version to use for building |
| `NO_PUSH` | No | false | Set to true to build without pushing to registry |

#### Process Flow

1. **Start Instance Stage**:
   - Spins up Kubernetes pod with Buildkit container
   - Resource limits: 8Gi memory

2. **Docker Credentials Stage**:
   - Downloads and configures `docker-credential-gcr`
   - Configures authentication for GCP Artifact Registry

3. **Build Docker Image Stage**:
   - Uses Buildkit frontend to build Dockerfile
   - Builds from `docker_image_template/` directory
   - Pushes to: `${CLOUD_REGION}-docker.pkg.dev/${CLOUD_PROJECT}/${AOSP_MIRROR_WORKLOADS_ENV_IMAGE_NAME}:${IMAGE_TAG}`

#### Key Features

- **Buildkit Integration**: Avoids Docker-in-Docker privilege issues
- **Registry Authentication**: Automatic GCP authentication setup
- **Conditional Push**: Can build without pushing for testing

#### Usage

```groovy
// First pipeline to run before any mirror operations
Android/Environment/Mirror/Docker Image Template
```

---

### 2. Create Mirror Infrastructure

**Location**: `create_mirror_infra/Jenkinsfile`

**Purpose**: Provisions the required GCP infrastructure for NFS-based mirror storage.

#### Parameters

| Parameter | Required | Default | Description |
|-----------|----------|---------|-------------|
| `IMAGE_TAG` | Yes | latest | Docker image tag for build environment |
| `MIRROR_VOLUME_CAPACITY_GB` | Yes | 2048 | Size of Filestore volume in GiB (min: 1024) |

#### Infrastructure Provisioned

1. **Google Cloud Filestore Instance**:
   - Regional persistent NFS storage
   - Capacity specified by `MIRROR_VOLUME_CAPACITY_GB`
   - Located in same region as platform

2. **Kubernetes Resources**:
   - Persistent Volume (PV) backed by Filestore
   - Persistent Volume Claim (PVC) for pod access

#### Process Flow

```mermaid
graph TD
    A[Start] --> B[Validate Parameters]
    B --> C[Create Kubernetes Pod]
    C --> D[Build TFVars JSON]
    D --> E[Run Terraform Init]
    E --> F[Run Terraform Apply]
    F --> G[Provision Filestore]
    G --> H[Create PV/PVC]
    H --> I[End]
```

#### Preset Properties (Non-configurable)

- **PVC Name**: `${AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME}`
- **Mount Path**: `${AOSP_MIRROR_PRESET_FILESTORE_PVC_MOUNT_PATH_IN_CONTAINER}`
- **Mirror Root**: `${MOUNT_PATH}/${AOSP_MIRROR_PRESET_MIRROR_ROOT_SUBDIR_NAME}`
- **Network**: `${AOSP_MIRROR_PRESET_NETWORK_NAME}`
- **Subnetwork**: `${AOSP_MIRROR_PRESET_SUBNETWORK_NAME}`

#### Important Notes

- **Volume Size**: Cannot be changed after creation; requires recreation to resize
- **Multiple Mirrors**: Single volume can host multiple mirrors in separate directories
- **Minimum Size**: 1024 GiB (1 TiB)
- **Recommended Size**: 2048 GiB for full AOSP mirror (~1946 GiB)

#### Build Blocker

Prevents concurrent execution with other mirror write operations:
- Blocks: `Android/Environment/Mirror/.*(create|delete|sync).*`
- Level: GLOBAL
- Queue Scan: BUILDABLE

#### Shell Script

**File**: `create_mirror_infra.sh`

**Key Operations**:
1. Validates terraform backend bucket and tfvars file
2. Changes to terraform directory
3. Runs `terraform init` with remote backend
4. Runs `terraform apply` with auto-approve
5. Provisions Filestore, PV, and PVC resources

---

### 3. Sync Mirror

**Location**: `sync_mirror/Jenkinsfile`

**Purpose**: Downloads a new AOSP mirror or syncs an existing mirror with upstream repositories.

#### Parameters

| Parameter | Required | Default | Description |
|-----------|----------|---------|-------------|
| `IMAGE_TAG` | Yes | latest | Docker image tag for build environment |
| `MIRROR_DIR` | Conditional | - | Directory name for the mirror (required if not syncing all) |
| `MIRROR_MANIFEST_URL` | Conditional | - | Git URL for manifest repository |
| `MIRROR_MANIFEST_REF` | Conditional | - | Git branch/tag reference for manifest |
| `MIRROR_MANIFEST_FILE` | Conditional | - | Manifest XML file name |
| `REPO_SYNC_JOBS` | Conditional | - | Number of parallel sync jobs for `repo sync` |
| `SYNC_ALL_EXISTING_MIRRORS` | No | false | Sync all existing mirrors instead of single mirror |

#### Process Flow

1. **Prerequisite Infra Check Stage**:
   - Verifies PVC exists in jenkins namespace
   - Validates required parameters
   - Uses lightweight pod without mirror mount

2. **Sync Mirror Operation Stage**:
   - Spins up high-spec Kubernetes pod with mirror mount
   - Runs init container to set NFS permissions
   - Executes `repo init` and `repo sync` operations
   - Supports both new mirror creation and existing mirror updates

#### Pod Specifications

**Standard Pod**:
- CPU: 7000m (7 cores)
- Memory: 13000Mi (~13 GB)
- Node Selector: `workloadLabel: android`
- Tolerations: android workload type

**High-Spec Pod** (for large mirrors):
- CPU: 98000m (98 cores)
- Memory: 180000Mi (~180 GB)
- Node Selector: `workloadLabel: android`
- Pod Anti-Affinity: Prevents scheduling with AAOS, Android Studio, or ASfP pods

#### Init Container

**Purpose**: Grant write permissions to NFS mount before main container starts

**Operations**:
1. Runs as root (UID 0)
2. Sets GID 1000 for mount path
3. Grants group write permissions (`g+w`)
4. Sets setgid bit (`g+s`) for permission inheritance
5. Uses BusyBox stable image

#### Main Container

**Security Context**:
- Runs as non-root user (UID 1000, GID 1000)
- fsGroup: 1000 (pod level)

**Volume Mount**:
- Path: `${AOSP_MIRROR_PRESET_FILESTORE_PVC_MOUNT_PATH_IN_CONTAINER}`
- Read/Write access

#### Key Features

- **Two Operation Modes**:
  1. Single mirror sync (new or existing)
  2. Sync all existing mirrors

- **Resource Optimization**:
  - Standard pods for typical mirrors
  - High-spec pods for large mirrors

- **Parallel Sync**:
  - Configurable number of parallel repo sync jobs
  - Optimizes sync time

- **Git Lock Handling**:
  - Retries on git lock file errors
  - Automatic cleanup and retry

#### Build Blocker

Not explicitly defined, but syncs can run concurrently with each other (separate mirrors).

---

### 4. Delete Mirror

**Location**: `delete_mirror/Jenkinsfile`

**Purpose**: Deletes individual mirrors or entire mirror infrastructure from GCP.

#### Parameters

| Parameter | Required | Default | Description |
|-----------|----------|---------|-------------|
| `IMAGE_TAG` | Yes | latest | Docker image tag for build environment |
| `CONFIRM_DELETE` | Yes | false | Must be true to proceed with deletion |
| `DELETE_ENTIRE_MIRROR_SETUP` | No | false | Delete entire infrastructure (Filestore + all mirrors) |
| `MIRROR_DIR_TO_DELETE` | Conditional | - | Specific mirror directory to delete (required if not deleting all) |

#### Process Flow

1. **Prerequisite Infra Check Stage**:
   - Validates deletion confirmation
   - Verifies PVC exists
   - Uses lightweight pod without mirror mount

2. **Delete Mirror Operation Stage**:
   - If `DELETE_ENTIRE_MIRROR_SETUP = true`:
     - Runs Terraform destroy
     - Removes Filestore instance
     - Removes PV and PVC
   - If deleting specific mirror:
     - Mounts mirror volume
     - Removes specified mirror directory

#### Dynamic Pod Template

Uses different pod templates based on operation:

**Without Mirror Mount** (full infrastructure deletion):
```yaml
serviceAccountName: TERRAFORM_WORKLOADS_SERVICE_ACCOUNT
containers:
  - name: aosp-mirror-delete-mirror-builder-container
    image: ${IMAGE}:${TAG}
    imagePullPolicy: Always
```

**With Mirror Mount** (specific mirror deletion):
```yaml
securityContext:
  runAsUser: 1000
  runAsGroup: 1000
  fsGroup: 1000
volumes:
  - name: ${PVC_NAME}
    persistentVolumeClaim:
      claimName: ${PVC_NAME}
```

#### Deletion Operations

**Full Infrastructure Deletion**:
1. Generates tfvars JSON
2. Runs `terraform init`
3. Runs `terraform destroy` with auto-approve
4. Removes all GCP resources

**Specific Mirror Deletion**:
1. Mounts NFS volume
2. Validates mirror directory exists
3. Deletes mirror directory contents
4. Removes empty directory

#### Safety Features

- **Confirmation Required**: `CONFIRM_DELETE` must be explicitly set
- **Build Blocker**: Prevents concurrent mirror operations
- **Validation**: Checks PVC existence before proceeding

#### Build Blocker

Prevents concurrent execution with other mirror write operations:
- Blocks: `(?i)Android/Environment/Mirror/.*/(create|delete|sync).*`
- Level: GLOBAL
- Queue Scan: BUILDABLE

---

## Directory Structure

```
mirror/
├── create_mirror_infra/
│   ├── Jenkinsfile                    # Pipeline definition
│   ├── create_mirror_infra.sh        # Terraform orchestration script
│   └── groovy/
│       └── job.groovy                 # Job DSL definition with parameters
│
├── delete_mirror/
│   ├── Jenkinsfile                    # Pipeline definition
│   ├── delete_mirror.sh               # Deletion orchestration script
│   └── groovy/
│       └── job.groovy                 # Job DSL definition with parameters
│
├── sync_mirror/
│   ├── Jenkinsfile                    # Pipeline definition
│   ├── sync_mirror.sh                 # Sync orchestration script
│   └── groovy/
│       └── job.groovy                 # Job DSL definition with parameters
│
├── docker_image_template/
│   ├── Dockerfile                     # Image definition for mirror operations
│   ├── Jenkinsfile                    # Pipeline definition
│   └── groovy/
│       └── job.groovy                 # Job DSL definition with parameters
│
├── terraform/
│   ├── backend.tf                     # Terraform backend configuration
│   ├── main.tf                        # Main resource definitions
│   ├── outputs.tf                     # Terraform outputs
│   ├── providers.tf                   # Provider configurations
│   └── variables.tf                   # Variable declarations
│
└── utils/
    └── utils.sh                       # Shared utility functions
```

---

## Common Configurations

### Kubernetes Pod Labels

All mirror build pods use the label:
```yaml
labels:
  aosp_mirror_build_pod: "true"
```

### Service Account

All pipelines use the same Kubernetes service account:
```
serviceAccountName: ${TERRAFORM_WORKLOADS_SERVICE_ACCOUNT}
```

### Image Registry Pattern

Docker images are stored in GCP Artifact Registry:
```
${CLOUD_REGION}-docker.pkg.dev/${CLOUD_PROJECT}/${AOSP_MIRROR_WORKLOADS_ENV_IMAGE_NAME}:${IMAGE_TAG}
```

### Volume Mount Pattern

Standard mount configuration for all pipelines:
```yaml
volumeMounts:
  - mountPath: ${AOSP_MIRROR_PRESET_FILESTORE_PVC_MOUNT_PATH_IN_CONTAINER}
    readOnly: false
    name: ${AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME}

volumes:
  - name: ${AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME}
    persistentVolumeClaim:
      claimName: ${AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME}
```

### Security Context

Standard security context for main containers:
```yaml
securityContext:
  runAsUser: 1000
  runAsGroup: 1000
  fsGroup: 1000  # Pod level
```

---

## Utilities

### utils.sh

**Location**: `utils/utils.sh`

**Purpose**: Provides shared functions for all mirror pipeline scripts.

#### Key Functions

##### Logging Functions

```bash
print_header()         # Prints formatted header messages
print_result()         # Prints indented result messages
log_info()            # Info-level logging
log_success()         # Success messages with green color
log_warning()         # Warning messages with yellow color
log_error()           # Error messages with red color (exits with code 1)
```

##### Validation Functions

```bash
validate_bucket_and_tfvars_args()  # Validates terraform backend and tfvars arguments
```

##### Terraform Functions

```bash
run_terraform_init()    # Initializes terraform with remote backend
run_terraform_apply()   # Applies terraform configuration with auto-approve
run_terraform_destroy() # Destroys terraform resources with auto-approve
```

##### Kubernetes Functions

```bash
check_aosp_mirror_pvc_exists()  # Checks if PVC exists in specified namespace
```

##### Git Functions

```bash
# Git lock error handling with automatic retry
# Pattern: "cannot lock ref 'refs/heads/.*.lock': File exists"
# Retry delay: 60 seconds
```

#### Global Variables

```bash
GIT_LOCK_ERR_PATTERN="cannot lock ref 'refs/heads/.*.lock': File exists"
RETRY_DELAY_SECONDS=60
```

---

## Terraform Infrastructure

### Files

**Location**: `terraform/`

#### backend.tf
Configures remote state storage in GCS:
```hcl
terraform {
  backend "gcs" {
    bucket = "${TF_BACKEND_BUCKET}"
    prefix = "aosp-mirror"
  }
}
```

#### main.tf
Defines primary resources:
- Google Cloud Filestore instance
- Kubernetes Persistent Volume
- Kubernetes Persistent Volume Claim

#### variables.tf
Input variables:
- `sdv_aosp_mirror_project_id`
- `sdv_aosp_mirror_region`
- `sdv_aosp_mirror_zone`
- `sdv_aosp_mirror_network_name`
- `sdv_aosp_mirror_subnetwork_name`
- `sdv_aosp_mirror_filestore_share_capacity_gb`

#### outputs.tf
Output values:
- Filestore instance details
- PVC information
- Connection endpoints

#### providers.tf
Provider configurations:
- Google Cloud provider
- Kubernetes provider

### TFVars Generation

All pipelines dynamically generate `.tfvars.json` files:

```groovy
def buildTfvarsMap(env, params) {
  return [
    sdv_aosp_mirror_project_id: "${env.CLOUD_PROJECT}",
    sdv_aosp_mirror_region: "${env.CLOUD_REGION}",
    sdv_aosp_mirror_zone: "${env.CLOUD_ZONE}",
    sdv_aosp_mirror_network_name: "${env.AOSP_MIRROR_PRESET_NETWORK_NAME}",
    sdv_aosp_mirror_subnetwork_name: "${env.AOSP_MIRROR_PRESET_SUBNETWORK_NAME}",
    // Additional parameters based on pipeline
  ]
}
```

---

## Pipeline Execution Order

### Initial Setup (One-time)

1. **Docker Image Template**
   - Build container image for mirror operations
   - Tag: Use semantic versioning or `latest`

2. **Create Mirror Infrastructure**
   - Provision Filestore instance
   - Create PV/PVC resources
   - Specify appropriate volume size

### Regular Operations

3. **Sync Mirror** (Repeatable)
   - Create new mirrors
   - Update existing mirrors
   - Sync all mirrors

4. **Delete Mirror** (As needed)
   - Delete specific mirror directories
   - Or destroy entire infrastructure

---

## Build Blocker Strategy

### Purpose
Prevents concurrent "write" operations within the Mirror domain to avoid resource conflicts and data corruption.

### Configuration

**Global Build Blocker**:
```groovy
buildBlocker(
  useBuildBlocker: true,
  blockLevel: 'GLOBAL',
  scanQueueFor: 'BUILDABLE',
  blockingJobs: '(?i)Android/Environment/Mirror/.*/(create|delete|sync).*'
)
```

**Additional Concurrent Build Prevention**:
```groovy
disableConcurrentBuilds()
```

### Impact

- Create, Delete, and Sync operations are mutually exclusive
- Multiple read-only operations can run concurrently
- Prevents Terraform state conflicts
- Avoids NFS mount contention

---

## Best Practices

### Volume Sizing

- **Minimum**: 1024 GiB (1 TiB)
- **Recommended**: 2048 GiB for full AOSP
- **Planning**: Consider growth and multiple mirrors
- **Note**: Size cannot be changed; requires recreation

### Mirror Organization

- Use descriptive directory names: `aosp-main`, `aosp-android-13`, etc.
- Keep mirrors isolated in separate directories
- Document manifest URLs and refs used

### Resource Management

- Use standard pods for typical mirrors
- Reserve high-spec pods for large mirrors (>100 GB)
- Monitor Filestore capacity regularly
- Clean up unused mirrors to free space

### Security

- All containers run as non-root (UID 1000)
- Init containers grant minimal required permissions
- Service accounts follow least privilege principle
- Secrets managed via Jenkins credentials

### Maintenance

- Regularly sync mirrors to stay current
- Monitor build logs for git lock errors
- Update Docker images periodically
- Review Terraform state for drift

### Error Handling

- Enable detailed logging with `set -eo pipefail`
- Review pipeline logs for failures
- Check Kubernetes pod events for infrastructure issues
- Verify PVC exists before running operations

---

## Troubleshooting

### Common Issues

#### PVC Not Found
**Error**: `PVC not found in namespace 'jenkins'`

**Solution**: Run "Create Mirror Infra" pipeline first

#### Git Lock Errors
**Error**: `cannot lock ref 'refs/heads/.*.lock': File exists`

**Solution**: Automatic retry built into sync pipeline (60s delay)

#### Insufficient Volume Space
**Error**: Filestore capacity exceeded

**Solution**: 
1. Delete unused mirrors
2. Or recreate with larger volume size

#### Pod Scheduling Failures
**Error**: Insufficient resources for high-spec pod

**Solution**:
1. Check node pool capacity
2. Verify tolerations and affinity rules
3. Scale node pool if needed

#### Permission Denied
**Error**: Cannot write to NFS mount

**Solution**: Verify init container ran successfully and set permissions

---

## References

### Related Documentation

- [Google Cloud Filestore Documentation](https://cloud.google.com/filestore/docs)
- [Kubernetes Persistent Volumes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)
- [AOSP Source Control Tools (repo)](https://source.android.com/docs/setup/download)
- [Terraform GCP Provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [Buildkit Documentation](https://github.com/moby/buildkit)

### Environment Variables Reference

| Variable | Type | Description |
|----------|------|-------------|
| `CLOUD_PROJECT` | String | GCP project ID |
| `CLOUD_REGION` | String | GCP region (e.g., us-central1) |
| `CLOUD_ZONE` | String | GCP zone (e.g., us-central1-a) |
| `CLOUD_BACKEND_BUCKET` | String | GCS bucket for Terraform state |
| `TERRAFORM_WORKLOADS_SERVICE_ACCOUNT` | String | K8s service account name |
| `AOSP_MIRROR_PRESET_FILESTORE_PVC_NAME` | String | PVC name for mirror storage |
| `AOSP_MIRROR_PRESET_FILESTORE_PVC_MOUNT_PATH_IN_CONTAINER` | String | Container mount path |
| `AOSP_MIRROR_PRESET_MIRROR_ROOT_SUBDIR_NAME` | String | Root subdirectory for mirrors |
| `AOSP_MIRROR_PRESET_NETWORK_NAME` | String | GCP VPC network name |
| `AOSP_MIRROR_PRESET_SUBNETWORK_NAME` | String | GCP subnet name |
| `AOSP_MIRROR_WORKLOADS_ENV_IMAGE_NAME` | String | Docker image repository |
| `BUILDKIT_RELEASE_TAG` | String | Buildkit version |
| `DOCKER_CREDENTIALS_URL` | String | URL for docker-credential-gcr |

---

## License

Copyright (c) 2025 Accenture, All Rights Reserved.

Licensed under the Apache License, Version 2.0. See LICENSE file for details.

---

**Last Updated**: January 8, 2026
**Documentation Version**: 1.0
**Maintained By**: Horizon Platform Team
