#!/bin/bash

# Script to safely cleanup the image processing pipeline
# Security: Ensures complete resource cleanup to prevent cost leaks

set -e

# Ensure using correct AWS profile
export AWS_PROFILE=iam-admin-general

PROJECT_NAME=${1:-"img-pipeline"}
REGION=${2:-"us-east-1"}
STACK_NAME="${PROJECT_NAME}-stack"

echo "🧹 Cleaning up Image Processing Pipeline..."
echo "Stack: $STACK_NAME"
echo "Region: $REGION"

# Warning prompt
echo "⚠️  This will delete all resources including S3 buckets and their contents!"
read -p "Are you sure you want to continue? (yes/no): " confirm

if [[ $confirm != "yes" ]]; then
    echo "❌ Cleanup cancelled"
    exit 1
fi

# Check if stack exists
if ! aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$REGION" 2>/dev/null; then
    echo "ℹ️  Stack $STACK_NAME not found, nothing to clean up"
    exit 0
fi

# Get bucket names before deletion
echo "📋 Getting resource information..."
RAW_BUCKET=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`RawImagesBucket`].OutputValue' \
    --output text 2>/dev/null || echo "")

PROCESSED_BUCKET=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`ProcessedImagesBucket`].OutputValue' \
    --output text 2>/dev/null || echo "")

# Empty S3 buckets (required before CloudFormation can delete them)
if [[ -n "$RAW_BUCKET" ]]; then
    echo "🗑️  Emptying raw images bucket: $RAW_BUCKET"
    aws s3 rm "s3://$RAW_BUCKET" --recursive --region "$REGION" 2>/dev/null || echo "Bucket already empty or doesn't exist"
fi

if [[ -n "$PROCESSED_BUCKET" ]]; then
    echo "🗑️  Emptying processed images bucket: $PROCESSED_BUCKET"
    aws s3 rm "s3://$PROCESSED_BUCKET" --recursive --region "$REGION" 2>/dev/null || echo "Bucket already empty or doesn't exist"
fi

# Delete CloudFormation stack
echo "🔥 Deleting CloudFormation stack..."
aws cloudformation delete-stack \
    --stack-name "$STACK_NAME" \
    --region "$REGION"

echo "⏳ Waiting for stack deletion to complete..."
aws cloudformation wait stack-delete-complete \
    --stack-name "$STACK_NAME" \
    --region "$REGION"

# Clean up layer bucket (optional)
LAYER_BUCKET="${PROJECT_NAME}-layers-$(aws sts get-caller-identity --query Account --output text)"
echo "🤔 Clean up layer bucket too? ($LAYER_BUCKET)"
read -p "Delete layer bucket? (yes/no): " cleanup_layer

if [[ $cleanup_layer == "yes" ]]; then
    echo "🗑️  Emptying and deleting layer bucket..."
    aws s3 rm "s3://$LAYER_BUCKET" --recursive --region "$REGION" 2>/dev/null || echo "Bucket already empty"
    aws s3 rb "s3://$LAYER_BUCKET" --region "$REGION" 2>/dev/null || echo "Bucket already deleted"
fi

# Clean up local files
echo "🧹 Cleaning up local deployment files..."
rm -f deployment-params.json
rm -f lambda-layer/sharp-layer.zip

echo "✅ Cleanup completed successfully!"
echo "💰 All AWS resources have been deleted to prevent ongoing costs"