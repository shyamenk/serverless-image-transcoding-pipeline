#!/bin/bash

# Script to deploy the image processing pipeline
# Security: Uses least privilege principles and secure defaults

set -e

# Ensure using correct AWS profile
export AWS_PROFILE=iam-admin-general

PROJECT_NAME=${1:-"img-pipeline"}
REGION=${2:-"us-east-1"}
STACK_NAME="${PROJECT_NAME}-stack"

echo "🚀 Deploying Image Processing Pipeline..."
echo "Stack: $STACK_NAME"
echo "Region: $REGION"

# Check if deployment parameters exist
if [[ ! -f "deployment-params.json" ]]; then
    echo "❌ deployment-params.json not found!"
    echo "💡 Run ./scripts/build-layer.sh first to build the Sharp layer"
    exit 1
fi

# Setup Lambda code bucket
echo "🪣 Setting up Lambda code bucket..."
./scripts/setup-lambda-bucket.sh "$PROJECT_NAME" "$REGION"

# Build Lambda function
echo "🔨 Building Lambda function..."
./scripts/build-lambda.sh

# Validate CloudFormation template
echo "✅ Validating CloudFormation template..."
aws cloudformation validate-template \
    --template-body file://cloudformation/image-pipeline.yml \
    --region "$REGION"

# Check if stack exists
if aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$REGION" 2>/dev/null; then
    echo "🔄 Updating existing stack..."
    OPERATION="update-stack"
else
    echo "🆕 Creating new stack..."
    OPERATION="create-stack"
fi

# Get account ID for bucket name
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAYER_BUCKET="${PROJECT_NAME}-layers-${ACCOUNT_ID}"
LAMBDA_BUCKET="${PROJECT_NAME}-lambda-${ACCOUNT_ID}"

# Upload Lambda function code to S3
echo "📤 Uploading Lambda function code to S3..."
aws s3 cp build/image-processor.zip "s3://$LAMBDA_BUCKET/image-processor.zip"

# Deploy stack with security best practices
aws cloudformation "$OPERATION" \
    --stack-name "$STACK_NAME" \
    --template-body file://cloudformation/image-pipeline.yml \
    --parameters \
        ParameterKey=ProjectName,ParameterValue="$PROJECT_NAME" \
        ParameterKey=LayerBucket,ParameterValue="$LAYER_BUCKET" \
        ParameterKey=LayerKey,ParameterValue="sharp-layer.zip" \
        ParameterKey=LambdaCodeBucket,ParameterValue="$LAMBDA_BUCKET" \
        ParameterKey=LambdaCodeKey,ParameterValue="image-processor.zip" \
    --capabilities CAPABILITY_NAMED_IAM \
    --region "$REGION" \
    --tags \
        Key=Project,Value="$PROJECT_NAME" \
        Key=Environment,Value=production \
        Key=ManagedBy,Value=CloudFormation

echo "⏳ Waiting for stack deployment to complete..."
aws cloudformation wait "stack-${OPERATION%-*}-complete" \
    --stack-name "$STACK_NAME" \
    --region "$REGION"

# Get stack outputs
echo "📋 Stack deployment completed! Here are the resources:"
aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue,Description]' \
    --output table

echo "✅ Deployment complete!"
echo "🧪 Test with: aws s3 cp test-image.jpg s3://$(aws cloudformation describe-stacks --stack-name $STACK_NAME --region $REGION --query 'Stacks[0].Outputs[?OutputKey==`RawImagesBucket`].OutputValue' --output text)/"