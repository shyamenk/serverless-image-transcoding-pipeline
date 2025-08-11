# Architecture Documentation

## System Architecture Diagram

```
                                    🌐 CLIENT
                                         │ Upload
                                         ▼
┌─────────────┐    S3 Event   ┌─────────────────────┐    Write        ┌─────────────────────┐
│   Raw S3    │ ─────────────▶│   Lambda Function   │ ───────────────▶│   Processed S3      │
│   Bucket    │               │  (Image Processing) │                 │     Bucket          │
│             │               │                     │                 │                     │
│ • JPEG      │◀──────────────│ • Sharp Library     │                 │ • WebP              │
│ • PNG       │    Read       │ • AWS SDK v3        │                 │ • Thumbnails        │
│ • GIF       │               │ • Node.js 18.x      │                 │ • Medium Size       │
└─────────────┘               └─────────────────────┘                 └─────────────────────┘
                                         │                                       │
                                         ▼ Write Metadata                       │ OAC Read
                               ┌─────────────────────┐                         │
                               │     DynamoDB        │                         │
                               │   (Metadata DB)     │                         │
                               │                     │                         ▼
                               │ • Processing Stats  │              ┌─────────────────────┐
                               │ • Image Metadata    │              │    CloudFront CDN   │
                               │ • Compression Info  │              │  (Global Delivery)  │
                               │ • Error Logging     │              └─────────────────────┘
                               └─────────────────────┘                         │ Deliver
                                                                               ▼
                                                                        🌐 CLIENT (Read)
```

## Component Details

### 📁 **S3 Storage Architecture**

#### Raw Images Bucket (`img-pipeline-raw-{account-id}`)
```
Bucket Configuration:
├── Versioning: Disabled (cost optimization)
├── Encryption: SSE-S3 (AES-256)
├── Public Access: Blocked
├── CORS: Enabled for web uploads
└── Event Notifications:
    └── Lambda Trigger on s3:ObjectCreated:*
```

#### Processed Images Bucket (`img-pipeline-processed-{account-id}`)
```
Bucket Structure:
├── webp/
│   ├── image1.webp
│   └── image2.webp
├── thumbnails/
│   ├── image1_thumb.jpg
│   └── image2_thumb.jpg
└── medium/
    ├── image1_medium.jpg
    └── image2_medium.jpg

Access Pattern:
├── Private bucket (no public access)
├── CloudFront OAC access only
└── Optimized for frequent reads
```

### ⚡ **Lambda Function Architecture**

#### Execution Environment
```yaml
Runtime: nodejs18.x
Memory: 1024 MB
Timeout: 300 seconds (5 minutes)
Layers:
  - Sharp Layer (image processing)
Environment Variables:
  - PROCESSED_BUCKET: Target bucket name
  - METADATA_TABLE: DynamoDB table name
```

#### Processing Pipeline
```javascript
Image Processing Workflow:
┌─────────────────┐
│  S3 Event       │
│  Triggers       │
│  Lambda         │
└─────────────────┘
         │
         ▼
┌─────────────────┐
│ Download Image  │
│ from Raw S3     │
└─────────────────┘
         │
         ▼
┌─────────────────┐
│ Extract         │
│ Metadata        │
│ (Sharp)         │
└─────────────────┘
         │
         ▼
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│ Generate        │    │ Generate        │    │ Generate        │
│ WebP Version    │    │ Thumbnail       │    │ Medium Size     │
│ (80% quality)   │    │ (300x300 max)   │    │ (800x600 max)   │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         │                       │                       │
         └───────────────────────┼───────────────────────┘
                                 ▼
                      ┌─────────────────┐
                      │ Upload All      │
                      │ Variants to     │
                      │ Processed S3    │
                      └─────────────────┘
                                 │
                                 ▼
                      ┌─────────────────┐
                      │ Save Metadata   │
                      │ to DynamoDB     │
                      └─────────────────┘
```

### 🗃️ **DynamoDB Schema Design**

#### Table: `img-pipeline-metadata`
```json
{
  "TableName": "img-pipeline-metadata",
  "KeySchema": [
    {
      "AttributeName": "imageId",
      "KeyType": "HASH"
    }
  ],
  "AttributeDefinitions": [
    {
      "AttributeName": "imageId",
      "AttributeType": "S"
    }
  ],
  "BillingMode": "PAY_PER_REQUEST"
}
```

#### Item Structure
```json
{
  "imageId": "test-image.jpg",
  "status": "processed",
  "timestamp": "2025-08-11T00:28:13.456Z",
  "originalSize": 21504,
  "webpSize": 5224,
  "compressionSavings": "75.7",
  "dimensions": {
    "width": 800,
    "height": 600
  },
  "formats": {
    "webp": "webp/test-image.webp",
    "thumbnail": "thumbnails/test-image_thumb.jpg",
    "medium": "medium/test-image_medium.jpg"
  }
}
```

### 🌐 **CloudFront CDN Architecture**

#### Distribution Configuration
```yaml
Distribution Settings:
  PriceClass: PriceClass_100 (US, Canada, Europe)
  Origins:
    - S3 Bucket: img-pipeline-processed-{account-id}
    - Origin Access Control: Enabled
  Behaviors:
    Default:
      ViewerProtocolPolicy: redirect-to-https
      AllowedMethods: [GET, HEAD, OPTIONS]
      CachedMethods: [GET, HEAD]
      TTL:
        Default: 86400 seconds (1 day)
        Maximum: 31536000 seconds (1 year)
```

#### Security Features
```yaml
Origin Access Control (OAC):
  Name: img-pipeline-oac
  OriginType: s3
  SigningBehavior: always
  SigningProtocol: sigv4

S3 Bucket Policy:
  Effect: Allow
  Principal: cloudfront.amazonaws.com
  Action: s3:GetObject
  Condition:
    StringEquals:
      AWS:SourceArn: arn:aws:cloudfront::{account}:distribution/{id}
```

## 🔄 **Data Flow Architecture**

### Upload → Process → Deliver Flow

```mermaid
sequenceDiagram
    participant User
    participant S3Raw as S3 Raw Bucket
    participant Lambda as Lambda Function
    participant S3Proc as S3 Processed Bucket
    participant DDB as DynamoDB
    participant CF as CloudFront

    User->>S3Raw: Upload image (PUT)
    S3Raw->>Lambda: Trigger event (s3:ObjectCreated)
    Lambda->>S3Raw: Download image (GET)
    Lambda->>Lambda: Process with Sharp
    Lambda->>S3Proc: Upload variants (PUT)
    Lambda->>DDB: Save metadata (PUT)
    User->>CF: Request processed image
    CF->>S3Proc: Fetch from origin (if cache miss)
    CF->>User: Deliver cached image
```

### Error Handling Flow

```mermaid
graph TD
    A[Lambda Invocation] --> B{Processing Success?}
    B -->|Yes| C[Upload Variants]
    B -->|No| D[Log Error]
    C --> E[Save Success Metadata]
    D --> F[Save Error Metadata]
    E --> G[Return Success]
    F --> H[Lambda Retry]
    H --> I{Max Retries?}
    I -->|No| A
    I -->|Yes| J[Dead Letter Queue]
```

## 🏗️ **Infrastructure Deployment Architecture**

### CloudFormation Stack Dependencies

```yaml
Deployment Order:
1. IAM Execution Role
   ├── Lambda basic execution permissions
   ├── S3 read/write permissions
   └── DynamoDB write permissions

2. DynamoDB Table
   ├── imageId partition key
   └── On-demand billing

3. Sharp Lambda Layer
   ├── Pre-built Sharp binaries
   └── Node.js dependencies

4. Lambda Function
   ├── Inline code (for simplicity)
   ├── Layer attachment
   └── Environment variables

5. Lambda Permission
   ├── S3 invoke permission
   └── Source ARN restriction

6. S3 Buckets
   ├── Raw bucket with event notification
   ├── Processed bucket (private)
   └── CORS configuration

7. Origin Access Control
   ├── CloudFront → S3 access
   └── Security policy

8. S3 Bucket Policy
   ├── CloudFront service principal
   └── Conditional access

9. CloudFront Distribution
   ├── OAC configuration
   ├── Caching behaviors
   └── Security headers
```

### Resource Naming Convention

```
Pattern: {ProjectName}-{ResourceType}-{AccountId}
Examples:
├── S3 Buckets:
│   ├── img-pipeline-raw-{account-id}
│   └── img-pipeline-processed-{account-id}
├── Lambda Function: img-pipeline-processor
├── DynamoDB Table: img-pipeline-metadata
├── IAM Role: img-pipeline-lambda-role
└── Lambda Layer: img-pipeline-sharp-layer
```

## 📊 **Performance Architecture**

### Scalability Characteristics

| Component | Scaling Method | Limits | Performance |
|-----------|---------------|---------|-------------|
| **S3** | Auto-scaling | No limits | 3,500 PUT/sec, 5,500 GET/sec |
| **Lambda** | Concurrent execution | 1,000 concurrent | 1000 req/sec per region |
| **DynamoDB** | On-demand scaling | 40,000 RCU/WCU | Single-digit milliseconds |
| **CloudFront** | Global edge network | No limits | <50ms global response |

### Latency Optimization

```
Processing Pipeline:
├── S3 Event → Lambda: ~100ms
├── Image Download: ~200ms (1MB image)
├── Sharp Processing: ~2000ms (3 formats)
├── Variant Upload: ~500ms (parallel)
├── Metadata Save: ~50ms
└── Total Processing: ~2.8 seconds

Content Delivery:
├── Cache Hit: ~20ms (edge location)
├── Cache Miss: ~200ms (origin fetch)
└── Global Average: ~50ms
```

## 🔒 **Security Architecture**

### Defense in Depth

```
Security Layers:
┌─────────────────────────────────┐
│        Application Layer        │
│  • Input validation             │
│  • File type restrictions       │
└─────────────────────────────────┘
┌─────────────────────────────────┐
│         Network Layer           │
│  • Private S3 buckets           │
│  • OAC-only access              │
└─────────────────────────────────┘
┌─────────────────────────────────┐
│        Identity Layer           │
│  • IAM least privilege          │
│  • Service-linked roles         │
└─────────────────────────────────┘
┌─────────────────────────────────┐
│         Data Layer              │
│  • S3 server-side encryption    │
│  • DynamoDB encryption at rest  │
└─────────────────────────────────┘
```

### Threat Model & Mitigations

| Threat | Mitigation | Implementation |
|--------|------------|----------------|
| **Malicious File Upload** | File type validation | Lambda code checks |
| **Data Exfiltration** | Private buckets + OAC | S3 bucket policies |
| **Privilege Escalation** | Least privilege IAM | Minimal permissions |
| **DDoS Attacks** | CloudFront protection | AWS Shield Standard |
| **Cost Attacks** | Resource limits | Lambda timeouts/memory |

This architecture provides a robust, scalable, and cost-effective solution for automated image processing with enterprise-grade security and performance characteristics.