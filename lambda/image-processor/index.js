const { S3Client, GetObjectCommand, PutObjectCommand } = require('@aws-sdk/client-s3');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, PutCommand } = require('@aws-sdk/lib-dynamodb');
const sharp = require('sharp');

const s3 = new S3Client();
const dynamodbClient = new DynamoDBClient();
const dynamodb = DynamoDBDocumentClient.from(dynamodbClient);

exports.handler = async (event) => {
    console.log('Event received:', JSON.stringify(event, null, 2));
    
    for (const record of event.Records) {
        const bucket = record.s3.bucket.name;
        const key = decodeURIComponent(record.s3.object.key.replace(/\+/g, ' '));
        
        console.log(`Processing: ${key} from bucket: ${bucket}`);
        
        try {
            // Download image
            const getObjectResponse = await s3.send(new GetObjectCommand({
                Bucket: bucket,
                Key: key
            }));
            
            const imageBuffer = Buffer.from(await getObjectResponse.Body.transformToByteArray());
            const originalSize = imageBuffer.length;
            
            // Get image metadata
            const metadata = await sharp(imageBuffer).metadata();
            console.log('Image metadata:', metadata);
            
            // Create different versions
            const baseName = key.replace(/\.[^/.]+$/, "");
            const processedBucket = process.env.PROCESSED_BUCKET;
            
            // WebP version (smaller file size)
            const webpBuffer = await sharp(imageBuffer)
                .webp({ quality: 80 })
                .toBuffer();
            
            // Thumbnail (300x300 max)
            const thumbnailBuffer = await sharp(imageBuffer)
                .resize(300, 300, { 
                    fit: 'inside', 
                    withoutEnlargement: true 
                })
                .jpeg({ quality: 80 })
                .toBuffer();
            
            // Medium size (800x600 max)
            const mediumBuffer = await sharp(imageBuffer)
                .resize(800, 600, { 
                    fit: 'inside', 
                    withoutEnlargement: true 
                })
                .jpeg({ quality: 85 })
                .toBuffer();
            
            // Upload all versions
            const uploads = [
                {
                    Key: `webp/${baseName}.webp`,
                    Body: webpBuffer,
                    ContentType: 'image/webp'
                },
                {
                    Key: `thumbnails/${baseName}_thumb.jpg`,
                    Body: thumbnailBuffer,
                    ContentType: 'image/jpeg'
                },
                {
                    Key: `medium/${baseName}_medium.jpg`,
                    Body: mediumBuffer,
                    ContentType: 'image/jpeg'
                }
            ];
            
            await Promise.all(uploads.map(upload => 
                s3.send(new PutObjectCommand({
                    Bucket: processedBucket,
                    Key: upload.Key,
                    Body: upload.Body,
                    ContentType: upload.ContentType
                }))
            ));
            
            // Calculate compression savings
            const webpSavings = ((originalSize - webpBuffer.length) / originalSize * 100).toFixed(1);
            
            // Save metadata to DynamoDB
            await dynamodb.send(new PutCommand({
                TableName: process.env.METADATA_TABLE,
                Item: {
                    imageId: key,
                    status: 'processed',
                    timestamp: new Date().toISOString(),
                    originalSize: originalSize,
                    webpSize: webpBuffer.length,
                    compressionSavings: webpSavings,
                    dimensions: {
                        width: metadata.width,
                        height: metadata.height
                    },
                    formats: {
                        webp: `webp/${baseName}.webp`,
                        thumbnail: `thumbnails/${baseName}_thumb.jpg`,
                        medium: `medium/${baseName}_medium.jpg`
                    }
                }
            }));
            
            console.log(`✅ Successfully processed ${key}`);
            console.log(`📊 Original: ${(originalSize/1024).toFixed(1)}KB → WebP: ${(webpBuffer.length/1024).toFixed(1)}KB (${webpSavings}% savings)`);
            
        } catch (error) {
            console.error(`❌ Error processing ${key}:`, error);
            
            // Log error to DynamoDB
            try {
                await dynamodb.send(new PutCommand({
                    TableName: process.env.METADATA_TABLE,
                    Item: {
                        imageId: key,
                        status: 'error',
                        timestamp: new Date().toISOString(),
                        error: error.message
                    }
                }));
            } catch (dbError) {
                console.error('Failed to log error to DynamoDB:', dbError);
            }
        }
    }
    
    return {
        statusCode: 200,
        body: JSON.stringify({ message: 'Processing completed' })
    };
};