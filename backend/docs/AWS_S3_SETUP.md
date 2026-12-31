# AWS S3 Setup Guide for SUBSCORE APP

This guide will help you set up AWS S3 for contract file storage.

## Prerequisites

- AWS Account (you mentioned you just created one ✓)
- AWS CLI installed (optional, but recommended)

## Step 1: Create an S3 Bucket

### Option A: Using AWS Console (Recommended for first-time setup)

1. **Log in to AWS Console**: https://console.aws.amazon.com
2. **Navigate to S3**:
   - Search for "S3" in the top search bar
   - Click "S3" to open the S3 console

3. **Create Bucket**:
   - Click "Create bucket"
   - **Bucket name**: `subscore-contracts-production` (must be globally unique)
     - If taken, try: `subscore-contracts-[your-company-name]`
   - **AWS Region**: Choose closest to your users (e.g., `us-east-1`)
   - **Block Public Access**: KEEP ALL CHECKMARKS ✓ (files should be private)
   - **Bucket Versioning**: Enable (recommended for safety)
   - **Encryption**: Enable server-side encryption (AES-256)
   - Click "Create bucket"

4. **Configure CORS** (if frontend needs direct access):
   - Click on your bucket name
   - Go to "Permissions" tab
   - Scroll to "Cross-origin resource sharing (CORS)"
   - Click "Edit" and paste:
   ```json
   [
     {
       "AllowedHeaders": ["*"],
       "AllowedMethods": ["GET", "PUT", "POST"],
       "AllowedOrigins": [
         "http://localhost:3000",
         "https://your-production-domain.com"
       ],
       "ExposeHeaders": ["ETag"]
     }
   ]
   ```

### Option B: Using AWS CLI

```bash
# Set your region and bucket name
REGION="us-east-1"
BUCKET_NAME="subscore-contracts-production"

# Create bucket
aws s3api create-bucket \
  --bucket $BUCKET_NAME \
  --region $REGION

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket $BUCKET_NAME \
  --versioning-configuration Status=Enabled

# Enable encryption
aws s3api put-bucket-encryption \
  --bucket $BUCKET_NAME \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "AES256"
      }
    }]
  }'
```

## Step 2: Create IAM User for Programmatic Access

1. **Navigate to IAM**:
   - Search for "IAM" in AWS Console
   - Click "Users" in the left sidebar
   - Click "Create user"

2. **Configure User**:
   - **User name**: `subscore-s3-user`
   - **Access type**: Select "Access key - Programmatic access"
   - Click "Next"

3. **Set Permissions**:
   - Select "Attach policies directly"
   - Search for "AmazonS3FullAccess" and check it
   - **OR** for better security, create custom policy (see below)
   - Click "Next"

4. **Review and Create**:
   - Review settings
   - Click "Create user"

5. **IMPORTANT**: Save credentials
   - **Access key ID**: `AKIA...` (save this)
   - **Secret access key**: (click "Show" and save this - you won't see it again!)

### Custom IAM Policy (Recommended for Production)

Instead of `AmazonS3FullAccess`, create a custom policy for better security:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:GetObject",
        "s3:DeleteObject",
        "s3:ListBucket",
        "s3:GetObjectMetadata"
      ],
      "Resource": [
        "arn:aws:s3:::subscore-contracts-production",
        "arn:aws:s3:::subscore-contracts-production/*"
      ]
    }
  ]
}
```

## Step 3: Configure Environment Variables

Add the following to your `.env` file:

```bash
# S3 Storage Configuration
STORAGE_TYPE=s3
S3_BUCKET_NAME=subscore-contracts-production
AWS_REGION=us-east-1
AWS_ACCESS_KEY_ID=AKIA...  # Your access key from Step 2
AWS_SECRET_ACCESS_KEY=...  # Your secret key from Step 2
```

**Security Note**:

- ⚠️ NEVER commit `.env` file to git
- ⚠️ Use environment variables in production (Vercel, Render, etc.)
- ⚠️ Rotate credentials regularly

## Step 4: Test the Connection

```bash
# Test with backend
cd backend
npm run dev

# In another terminal, test upload
curl -X POST http://localhost:4000/api/test/s3-upload \
  -H "Content-Type: multipart/form-data" \
  -F "file=@./test.pdf"
```

## Step 5: Production Deployment

### For Render.com:

1. Go to your Render service dashboard
2. Navigate to "Environment" tab
3. Add each environment variable:
   - `STORAGE_TYPE`: `s3`
   - `S3_BUCKET_NAME`: `subscore-contracts-production`
   - `AWS_REGION`: `us-east-1`
   - `AWS_ACCESS_KEY_ID`: (paste your key)
   - `AWS_SECRET_ACCESS_KEY`: (paste your secret)

### For Vercel:

```bash
vercel env add STORAGE_TYPE
vercel env add S3_BUCKET_NAME
vercel env add AWS_REGION
vercel env add AWS_ACCESS_KEY_ID
vercel env add AWS_SECRET_ACCESS_KEY
```

## Cost Optimization Tips

1. **S3 Lifecycle Policies**:
   - Move old contracts to Glacier after 90 days
   - Delete temporary files after 7 days

2. **CloudFront CDN** (Optional):
   - Add CloudFront in front of S3 for faster downloads
   - Reduces S3 data transfer costs

3. **S3 Intelligent-Tiering**:
   - Automatically moves objects between access tiers
   - Can save 50%+ on storage costs

## Monitoring

### View S3 Metrics:

1. Go to S3 Console → Your bucket
2. Click "Metrics" tab
3. View:
   - Storage size
   - Number of objects
   - Request metrics

### Set up Billing Alerts:

1. Go to AWS Billing Console
2. Create budget alert for S3 costs
3. Get email when costs exceed threshold

## Security Checklist

- ✅ Block all public access enabled
- ✅ Encryption enabled
- ✅ Versioning enabled
- ✅ IAM user with minimal permissions
- ✅ Credentials in environment variables (not code)
- ✅ CORS configured for your domains only
- ✅ Bucket policy restricts access
- ✅ Cloudtrail logging enabled (optional)

## Troubleshooting

### Error: "Access Denied"

- Check IAM permissions
- Verify bucket name matches environment variable
- Ensure AWS credentials are correct

### Error: "Bucket already exists"

- Bucket names are globally unique
- Try a different name

### Files not uploading

- Check server logs for detailed error
- Verify AWS credentials in environment
- Check bucket region matches AWS_REGION

## Next Steps

Once S3 is configured:

1. ✅ Test upload/download locally
2. ✅ Deploy with S3 environment variables
3. ✅ Migrate existing local files to S3 (if any)
4. ✅ Set up CloudFront (optional, for performance)
5. ✅ Configure lifecycle policies (optional, for cost savings)
