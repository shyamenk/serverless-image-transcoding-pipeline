# Lambda Functions

This directory contains all Lambda functions for the Image Transcoding Pipeline.

## Structure

```
lambda/
├── README.md
└── image-processor/
    ├── package.json    # Dependencies and metadata
    └── index.js        # Main Lambda function code
```

## Functions

### image-processor

The main image processing Lambda function that handles:
- Image format conversion (JPEG/PNG → WebP)
- Thumbnail generation (300x300 max)
- Medium size generation (800x600 max)
- Metadata extraction and storage
- Error handling and logging

#### Dependencies
- `@aws-sdk/client-s3` - S3 operations
- `@aws-sdk/client-dynamodb` - DynamoDB operations
- `@aws-sdk/lib-dynamodb` - DynamoDB document client
- `sharp` - Image processing (provided via Lambda layer)

#### Environment Variables
- `PROCESSED_BUCKET` - Target S3 bucket for processed images
- `METADATA_TABLE` - DynamoDB table for image metadata

#### Triggers
- S3 ObjectCreated events from the raw images bucket

## Development

### Building
The Lambda function is built using the `scripts/build-lambda.sh` script, which:
1. Creates a clean build environment
2. Installs production dependencies
3. Removes unnecessary files
4. Creates a deployment zip package

### Deployment
The function is deployed as part of the CloudFormation stack via:
1. Build script creates `build/image-processor.zip`
2. Deploy script uploads to S3
3. CloudFormation references the S3 object

### Local Testing
To test the function locally:

```bash
cd lambda/image-processor
npm install
node -e "
const { handler } = require('./index');
const mockEvent = {
  Records: [{
    s3: {
      bucket: { name: 'test-bucket' },
      object: { key: 'test-image.jpg' }
    }
  }]
};
handler(mockEvent).then(console.log);
"
```

## Security Considerations

- Function runs with minimal IAM permissions
- Only has access to designated S3 buckets and DynamoDB table
- Input validation on S3 object keys
- Error logging without exposing sensitive data
- Timeout and memory limits prevent resource exhaustion