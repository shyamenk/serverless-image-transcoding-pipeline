#!/bin/bash

# Script to build and upload Sharp Lambda Layer
# Security: Creates isolated layer with minimal dependencies

set -e  # Exit on error

# Ensure using correct AWS profile
export AWS_PROFILE=iam-admin-general

PROJECT_NAME=${1:-"img-pipeline"}
REGION=${2:-"us-east-1"}

echo "🔧 Building Sharp Lambda Layer..."
echo "Project: $PROJECT_NAME"
echo "Region: $REGION"

# Create temporary build directory
BUILD_DIR=$(mktemp -d)
echo "📂 Build directory: $BUILD_DIR"

# Security: Clean up on exit
trap "rm -rf $BUILD_DIR" EXIT

# Copy layer structure
mkdir -p "$BUILD_DIR/nodejs"
cp lambda-layer/nodejs/package.json "$BUILD_DIR/nodejs/"

cd "$BUILD_DIR/nodejs"

# Install only production dependencies
echo "📦 Installing Sharp for Lambda runtime..."
npm install --production --platform=linux --arch=x64

# Security: Remove unnecessary files to reduce attack surface
echo "🧹 Cleaning up unnecessary files..."
find node_modules -name "*.md" -delete
find node_modules -name "*.txt" -delete
find node_modules -name "test" -type d -exec rm -rf {} + 2>/dev/null || true
find node_modules -name "tests" -type d -exec rm -rf {} + 2>/dev/null || true
find node_modules -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true

# Create zip file
cd "$BUILD_DIR"
ZIP_FILE="sharp-layer-$(date +%Y%m%d-%H%M%S).zip"
echo "📦 Creating layer zip: $ZIP_FILE"
zip -r "$ZIP_FILE" nodejs/ > /dev/null

# Create S3 bucket for layers if it doesn't exist
LAYER_BUCKET="${PROJECT_NAME}-layers-$(aws sts get-caller-identity --query Account --output text)"

echo "🪣 Checking S3 bucket: $LAYER_BUCKET"
if ! aws s3 ls "s3://$LAYER_BUCKET" 2>/dev/null; then
    echo "🆕 Creating S3 bucket for layers..."
    aws s3 mb "s3://$LAYER_BUCKET" --region "$REGION"
    
    # Security: Block public access
    aws s3api put-public-access-block \
        --bucket "$LAYER_BUCKET" \
        --public-access-block-configuration \
        "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
    
    # Enable versioning for layer management
    aws s3api put-bucket-versioning \
        --bucket "$LAYER_BUCKET" \
        --versioning-configuration Status=Enabled
fi

# Upload layer to S3
echo "⬆️  Uploading layer to S3..."
aws s3 cp "$ZIP_FILE" "s3://$LAYER_BUCKET/sharp-layer.zip" --region "$REGION"

# Copy to original location for local reference
cp "$ZIP_FILE" "../lambda-layer/sharp-layer.zip"

echo "✅ Layer built and uploaded successfully!"
echo "🔗 S3 Location: s3://$LAYER_BUCKET/sharp-layer.zip"
echo "📋 Use these parameters when deploying CloudFormation:"
echo "   LayerBucket: $LAYER_BUCKET"
echo "   LayerKey: sharp-layer.zip"

# Save deployment parameters for easy reference
cat > "../deployment-params.json" << EOF
{
    "Parameters": [
        {
            "ParameterKey": "ProjectName",
            "ParameterValue": "$PROJECT_NAME"
        },
        {
            "ParameterKey": "LayerBucket", 
            "ParameterValue": "$LAYER_BUCKET"
        },
        {
            "ParameterKey": "LayerKey",
            "ParameterValue": "sharp-layer.zip"
        }
    ]
}
EOF

echo "💾 Deployment parameters saved to deployment-params.json"