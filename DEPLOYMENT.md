# 🚀 Deployment Guide

## Quick Start

### 1. Build and Upload Sharp Layer
```bash
./scripts/build-layer.sh [project-name] [region]
```
**Example:**
```bash
./scripts/build-layer.sh img-pipeline us-east-1
```

### 2. Deploy Infrastructure
```bash
./scripts/deploy-stack.sh [project-name] [region]
```

### 3. Test the Pipeline
```bash
# Upload a test image
aws s3 cp your-image.jpg s3://your-raw-bucket/
```

## 🔧 Scripts Overview

| Script | Purpose | Security Features |
|--------|---------|-------------------|
| `build-layer.sh` | Creates optimized Sharp layer | • Removes test files<br>• Blocks public S3 access<br>• Enables versioning |
| `deploy-stack.sh` | Deploys CloudFormation stack | • Validates templates<br>• Uses least privilege IAM<br>• Tags resources |
| `cleanup-stack.sh` | Safe resource cleanup | • Empties S3 buckets<br>• Confirms destructive actions<br>• Prevents cost leaks |

## 🔒 Security Features

- **IAM Roles**: Minimal required permissions only
- **S3 Security**: Public access blocked for layer bucket
- **Layer Isolation**: Clean builds with minimal attack surface
- **Resource Tagging**: Full traceability of resources
- **Secure Cleanup**: Prevents accidental data loss

## 📁 Generated Files

- `deployment-params.json` - CloudFormation parameters
- `lambda-layer/sharp-layer.zip` - Local layer copy
- Layer uploaded to S3 with timestamp naming

## ⚠️ Troubleshooting

**Layer Creation Failed**: Check AWS credentials and S3 permissions
**Stack Deployment Failed**: Verify template syntax and parameter values
**Permission Denied**: Ensure IAM user has CloudFormation and S3 access

## 💰 Cost Management

Run cleanup script when done testing:
```bash
./scripts/cleanup-stack.sh img-pipeline us-east-1
```