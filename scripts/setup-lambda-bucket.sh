#!/bin/bash

set -e

# Ensure using correct AWS profile
export AWS_PROFILE=iam-admin-general

PROJECT_NAME=${1:-"img-pipeline"}
REGION=${2:-"us-east-1"}

echo "🪣 Setting up Lambda code bucket..."

# Get account ID
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAMBDA_BUCKET="${PROJECT_NAME}-lambda-${ACCOUNT_ID}"

echo "Bucket name: $LAMBDA_BUCKET"
echo "Region: $REGION"

# Check if bucket exists
if aws s3api head-bucket --bucket "$LAMBDA_BUCKET" 2>/dev/null; then
    echo "✅ Bucket $LAMBDA_BUCKET already exists"
else
    echo "🔨 Creating bucket $LAMBDA_BUCKET..."
    
    if [ "$REGION" == "us-east-1" ]; then
        # us-east-1 doesn't need location constraint
        aws s3api create-bucket --bucket "$LAMBDA_BUCKET"
    else
        aws s3api create-bucket \
            --bucket "$LAMBDA_BUCKET" \
            --region "$REGION" \
            --create-bucket-configuration LocationConstraint="$REGION"
    fi
    
    # Enable versioning for code deployment
    aws s3api put-bucket-versioning \
        --bucket "$LAMBDA_BUCKET" \
        --versioning-configuration Status=Enabled
    
    echo "✅ Lambda code bucket created successfully"
fi

echo "📦 Bucket ready for Lambda code deployment"