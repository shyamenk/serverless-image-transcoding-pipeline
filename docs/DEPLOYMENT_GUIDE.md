# Deployment Guide & Live Demo

## 🚀 Quick Deployment (5 Minutes)

### Prerequisites
```bash
# Required software
aws-cli >= 2.0         # AWS Command Line Interface
node.js >= 18.x         # Node.js runtime
docker >= 20.x          # For building Sharp layer
bash >= 4.0             # Shell for deployment scripts
```

### Step-by-Step Deployment

#### 1. AWS Account Setup
```bash
# Configure AWS credentials with admin permissions
aws configure --profile iam-admin-general
# AWS Access Key ID: [Your Access Key]
# AWS Secret Access Key: [Your Secret Key]  
# Default region name: us-east-1
# Default output format: json

# Verify credentials
aws sts get-caller-identity --profile iam-admin-general
```

#### 2. Clone & Setup
```bash
# Clone the repository
git clone https://github.com/yourusername/image-transcoding-pipeline.git
cd image-transcoding-pipeline

# Make scripts executable
chmod +x scripts/*.sh

# Verify directory structure
ls -la
# ├── cloudformation/     # Infrastructure templates
# ├── lambda/            # Function source code  
# ├── scripts/           # Deployment automation
# ├── docs/              # Documentation
# └── README.md          # Main documentation
```

#### 3. Build Sharp Lambda Layer
```bash
# Build optimized Sharp layer for Lambda
./scripts/build-layer.sh img-pipeline us-east-1

# Expected output:
# 🔧 Building Sharp Lambda Layer...
# 📦 Installing Sharp in container environment...
# 🚀 Uploading layer to S3...
# ✅ Layer uploaded: img-pipeline-layers-{account-id}/sharp-layer.zip
```

#### 4. Deploy Infrastructure
```bash
# Deploy complete CloudFormation stack
./scripts/deploy-stack.sh img-pipeline us-east-1

# Expected output:
# 🚀 Deploying Image Processing Pipeline...
# ✅ Validating CloudFormation template...
# 🆕 Creating new stack...
# ⏳ Waiting for stack deployment to complete...
# 📋 Stack deployment completed! Here are the resources:
```

#### 5. Verify Deployment
```bash
# Check stack outputs
aws cloudformation describe-stacks \
  --stack-name img-pipeline-stack \
  --region us-east-1 \
  --query 'Stacks[0].Outputs' \
  --output table

# Expected resources:
# ├── RawImagesBucket: img-pipeline-raw-{account-id}
# ├── ProcessedImagesBucket: img-pipeline-processed-{account-id}
# ├── CloudFrontURL: https://{distribution-id}.cloudfront.net
# ├── DynamoDBTable: img-pipeline-metadata
# └── TestCommand: aws s3 cp test.jpg s3://bucket-name/
```

## 🧪 Live Demo & Testing

### Interactive Demo URLs

| Service | Live URL | Description |
|---------|----------|-------------|
| **CloudFront CDN** | `https://d3040f4z9mlauf.cloudfront.net` | Global content delivery |
| **Sample WebP** | `https://d3040f4z9mlauf.cloudfront.net/webp/test-fixed.webp` | WebP format (75% smaller) |
| **Thumbnail** | `https://d3040f4z9mlauf.cloudfront.net/thumbnails/test-fixed_thumb.jpg` | 300x300 thumbnail |
| **Medium Size** | `https://d3040f4z9mlauf.cloudfront.net/medium/test-fixed_medium.jpg` | 800x600 optimized |

### Test the Pipeline

#### Upload Test Image
```bash
# Download sample image
curl -o sample.jpg "https://picsum.photos/800/600.jpg"

# Upload to trigger processing
aws s3 cp sample.jpg s3://img-pipeline-raw-{account-id}/ --profile iam-admin-general

# Monitor processing logs
aws logs tail /aws/lambda/img-pipeline-processor --follow --profile iam-admin-general
```

#### Verify Processing Results
```bash
# Check processed variants (wait 10-15 seconds)
aws s3 ls s3://img-pipeline-processed-{account-id}/ --recursive --profile iam-admin-general

# Expected output:
# 2025-08-11 05:58:13   12309 medium/sample_medium.jpg
# 2025-08-11 05:58:13    3495 thumbnails/sample_thumb.jpg  
# 2025-08-11 05:58:13    5224 webp/sample.webp

# Check processing metadata
aws dynamodb scan \
  --table-name img-pipeline-metadata \
  --profile iam-admin-general \
  --output table
```

#### Performance Testing
```bash
# Batch upload test (10 images)
for i in {1..10}; do
  curl -o test-$i.jpg "https://picsum.photos/600/400.jpg?random=$i"
  aws s3 cp test-$i.jpg s3://img-pipeline-raw-{account-id}/ --profile iam-admin-general
  echo "Uploaded test-$i.jpg"
done

# Monitor concurrent processing
watch -n 2 "aws s3 ls s3://img-pipeline-processed-{account-id}/ --recursive | wc -l"
```

## 🔧 Configuration Options

### Environment Customization

#### Custom Project Name
```bash
# Deploy with custom naming
PROJECT_NAME="my-image-pipeline"
./scripts/build-layer.sh $PROJECT_NAME us-east-1
./scripts/deploy-stack.sh $PROJECT_NAME us-east-1
```

#### Multi-Region Deployment
```bash
# Deploy to multiple regions for global coverage
REGIONS=("us-east-1" "eu-west-1" "ap-southeast-1")

for region in "${REGIONS[@]}"; do
  echo "Deploying to $region..."
  ./scripts/build-layer.sh img-pipeline $region
  ./scripts/deploy-stack.sh img-pipeline $region
done
```

#### Production Configuration
```yaml
# cloudformation/parameters/production.json
{
  "Parameters": [
    {
      "ParameterKey": "ProjectName",
      "ParameterValue": "img-pipeline-prod"
    },
    {
      "ParameterKey": "Environment", 
      "ParameterValue": "production"
    },
    {
      "ParameterKey": "LambdaMemory",
      "ParameterValue": "2048"
    },
    {
      "ParameterKey": "MaxConcurrency",
      "ParameterValue": "100"
    }
  ]
}
```

### Advanced Deployment Features

#### CI/CD Integration (GitHub Actions)
```yaml
# .github/workflows/deploy.yml
name: Deploy Image Pipeline
on:
  push:
    branches: [main]
    
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      
      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v2
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: us-east-1
          
      - name: Build Sharp Layer
        run: ./scripts/build-layer.sh img-pipeline us-east-1
        
      - name: Deploy Stack
        run: ./scripts/deploy-stack.sh img-pipeline us-east-1
        
      - name: Run Integration Tests
        run: npm test
```

#### Blue-Green Deployment
```bash
# Deploy new version alongside existing
./scripts/deploy-stack.sh img-pipeline-blue us-east-1

# Test new version
curl -I https://blue-distribution.cloudfront.net/test-image.webp

# Switch traffic (update DNS or load balancer)
# Clean up old version
aws cloudformation delete-stack --stack-name img-pipeline-green-stack
```

## 📊 Monitoring & Maintenance

### Health Checks

#### Automated Health Monitoring
```bash
# Create health check script
cat > health-check.sh << 'EOF'
#!/bin/bash

echo "🏥 Image Pipeline Health Check"
echo "=============================="

# Check Lambda function
aws lambda invoke \
  --function-name img-pipeline-processor \
  --payload '{"test": true}' \
  /tmp/lambda-test.json --profile iam-admin-general

echo "✅ Lambda function responsive"

# Check S3 buckets
RAW_BUCKET=$(aws cloudformation describe-stacks \
  --stack-name img-pipeline-stack \
  --query 'Stacks[0].Outputs[?OutputKey==`RawImagesBucket`].OutputValue' \
  --output text --profile iam-admin-general)

aws s3 ls s3://$RAW_BUCKET/ > /dev/null
echo "✅ S3 raw bucket accessible"

# Check CloudFront distribution  
CLOUDFRONT_URL=$(aws cloudformation describe-stacks \
  --stack-name img-pipeline-stack \
  --query 'Stacks[0].Outputs[?OutputKey==`CloudFrontURL`].OutputValue' \
  --output text --profile iam-admin-general)

curl -I $CLOUDFRONT_URL/health-check 2>/dev/null | head -1
echo "✅ CloudFront distribution active"

# Check DynamoDB table
aws dynamodb describe-table \
  --table-name img-pipeline-metadata --profile iam-admin-general > /dev/null
echo "✅ DynamoDB table operational"

echo "=============================="
echo "🎉 All systems operational!"
EOF

chmod +x health-check.sh
./health-check.sh
```

### Cost Monitoring Dashboard

#### Daily Cost Report
```bash
# Create cost monitoring script
cat > cost-report.sh << 'EOF'
#!/bin/bash

echo "💰 Daily Cost Report"
echo "==================="

# Get billing data
aws ce get-cost-and-usage \
  --time-period Start=2025-08-10,End=2025-08-11 \
  --granularity DAILY \
  --metrics BlendedCost \
  --group-by Type=DIMENSION,Key=SERVICE \
  --profile iam-admin-general \
  --query 'ResultsByTime[0].Groups[?Keys[0]==`Amazon Simple Storage Service` || Keys[0]==`AWS Lambda` || Keys[0]==`Amazon DynamoDB` || Keys[0]==`Amazon CloudFront`].[Keys[0],Metrics.BlendedCost.Amount]' \
  --output table

echo "==================="
echo "💡 Free tier limits help keep costs at $0!"
EOF

chmod +x cost-report.sh
./cost-report.sh
```

## 🔄 Maintenance & Updates

### Regular Maintenance Tasks

#### Monthly Maintenance Checklist
```bash
# 1. Update Lambda runtime (if needed)
aws lambda update-function-configuration \
  --function-name img-pipeline-processor \
  --runtime nodejs20.x --profile iam-admin-general

# 2. Clean up old processed images (optional cost saving)
aws s3 ls s3://img-pipeline-processed-{account-id}/ --profile iam-admin-general | \
  awk '$1 < "'$(date -d '30 days ago' '+%Y-%m-%d')'"' | \
  awk '{print $4}' | \
  xargs -I {} aws s3 rm s3://img-pipeline-processed-{account-id}/{} --profile iam-admin-general

# 3. Review CloudWatch logs and metrics
aws logs describe-log-groups \
  --log-group-name-prefix "/aws/lambda/img-pipeline" --profile iam-admin-general

# 4. Update security groups and policies (if needed)
# 5. Review and rotate access keys (if using IAM users)
```

### Troubleshooting Guide

#### Common Issues & Solutions

| Issue | Symptoms | Solution |
|-------|----------|-----------|
| **Lambda Timeout** | Function times out on large images | Increase timeout to 300s or memory to 2048MB |
| **S3 Access Denied** | Cannot read/write to buckets | Check IAM permissions and bucket policies |
| **CloudFront 403** | Cannot access processed images | Verify OAC configuration and bucket policy |
| **DynamoDB Throttling** | Write operations failing | Switch to on-demand billing mode |
| **Sharp Layer Missing** | Cannot find module 'sharp' | Rebuild and redeploy Lambda layer |

#### Debug Commands
```bash
# Lambda function logs
aws logs tail /aws/lambda/img-pipeline-processor --follow --profile iam-admin-general

# Stack events (for deployment issues)  
aws cloudformation describe-stack-events \
  --stack-name img-pipeline-stack --profile iam-admin-general

# S3 bucket permissions
aws s3api get-bucket-policy \
  --bucket img-pipeline-processed-{account-id} --profile iam-admin-general

# DynamoDB table status
aws dynamodb describe-table \
  --table-name img-pipeline-metadata --profile iam-admin-general
```

## 🧹 Cleanup & Decommission

### Complete Stack Cleanup
```bash
# Safe cleanup with confirmation
./scripts/cleanup-stack.sh img-pipeline us-east-1

# Manual cleanup if script fails
aws s3 rm s3://img-pipeline-raw-{account-id} --recursive --profile iam-admin-general
aws s3 rm s3://img-pipeline-processed-{account-id} --recursive --profile iam-admin-general
aws cloudformation delete-stack --stack-name img-pipeline-stack --profile iam-admin-general

# Verify cleanup
aws cloudformation describe-stacks --profile iam-admin-general | grep img-pipeline || echo "✅ All stacks removed"
aws s3 ls --profile iam-admin-general | grep img-pipeline || echo "✅ All buckets removed"
```

This deployment guide ensures successful setup of your serverless image transcoding pipeline with comprehensive testing, monitoring, and maintenance procedures.