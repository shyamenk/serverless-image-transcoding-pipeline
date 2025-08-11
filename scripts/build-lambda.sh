#!/bin/bash

set -e

echo "🔨 Building Lambda function..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Get the directory of this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
LAMBDA_DIR="$PROJECT_ROOT/lambda/image-processor"
BUILD_DIR="$PROJECT_ROOT/build"

echo -e "${YELLOW}📁 Project root: $PROJECT_ROOT${NC}"
echo -e "${YELLOW}📦 Lambda directory: $LAMBDA_DIR${NC}"

# Create build directory
mkdir -p "$BUILD_DIR"

# Clean previous build
rm -f "$BUILD_DIR/image-processor.zip"

# Create temporary directory for building
TEMP_DIR=$(mktemp -d)
echo -e "${YELLOW}🔧 Building in temporary directory: $TEMP_DIR${NC}"

# Copy Lambda function files
cp -r "$LAMBDA_DIR"/* "$TEMP_DIR/"

# Install dependencies (excluding dev dependencies)
echo -e "${YELLOW}📥 Installing production dependencies...${NC}"
cd "$TEMP_DIR"
npm install --production

# Remove unnecessary files
rm -f package-lock.json
rm -rf node_modules/.cache
find node_modules -name "*.md" -delete
find node_modules -name "*.txt" -delete
find node_modules -name "LICENSE*" -delete

# Create zip file
echo -e "${YELLOW}📦 Creating deployment package...${NC}"
zip -r "$BUILD_DIR/image-processor.zip" . -q

# Clean up
rm -rf "$TEMP_DIR"

# Get file size
FILE_SIZE=$(ls -lh "$BUILD_DIR/image-processor.zip" | awk '{print $5}')

echo -e "${GREEN}✅ Lambda function built successfully!${NC}"
echo -e "${GREEN}📦 Package created: $BUILD_DIR/image-processor.zip ($FILE_SIZE)${NC}"

# Verify the zip contents
echo -e "${YELLOW}📋 Package contents:${NC}"
unzip -l "$BUILD_DIR/image-processor.zip" | head -20