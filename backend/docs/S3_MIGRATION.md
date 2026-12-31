# S3 File Storage Migration Guide

This guide explains how to migrate existing local contract files to AWS S3 for production-ready, scalable storage.

## Why S3?

AWS S3 provides:

- **Scalability**: Store unlimited files without worrying about disk space
- **Durability**: 99.999999999% (11 9's) durability
- **Cost-Effective**: Pay only for storage used (~$0.023/GB/month)
- **Global CDN**: Fast file access from anywhere via CloudFront
- **Backup & Versioning**: Built-in backup and version control
- **Security**: Encryption at rest and in transit

## Prerequisites

Before migration:

1. **AWS Account Setup**
   - Create AWS account at https://aws.amazon.com
   - Create IAM user with S3 access
   - Generate access key and secret key

2. **S3 Bucket Setup**
   - Create S3 bucket (e.g., `subscore-contracts-production`)
   - Enable versioning (recommended)
   - Configure bucket policy for access control
   - Enable server-side encryption

3. **Environment Variables**
   ```bash
   # Backend .env
   STORAGE_TYPE=s3
   AWS_REGION=us-east-2
   AWS_ACCESS_KEY_ID=your-access-key-id
   AWS_SECRET_ACCESS_KEY=your-secret-access-key
   S3_BUCKET_NAME=subscore-contracts-production
   ```

## Migration Process

### Step 1: Verify Current State

Check how many files need to be migrated:

```bash
cd backend
find ./uploads -type f | wc -l
```

### Step 2: Dry Run (Preview Migration)

Run migration in dry-run mode to preview changes without modifying anything:

```bash
npm run migrate:s3:dry-run
```

This will show:

- Which files will be migrated
- File sizes and types
- Expected S3 keys
- Database records that will be updated

**Review the output carefully** before proceeding.

### Step 3: Run Migration

Execute the actual migration:

```bash
npm run migrate:s3
```

The script will:

1. Fetch all contracts with local file paths from database
2. For each contract:
   - Read the local file
   - Upload to S3 with proper organization structure
   - Update database record with S3 URL
   - Log success/failure
3. Display summary of results

**IMPORTANT**: The script does NOT delete local files automatically. This is a safety measure.

### Step 4: Verify Migration

After migration, verify files are accessible:

1. **Check S3 Console**
   - Log in to AWS Console
   - Navigate to S3 bucket
   - Verify files are present with correct structure:
     ```
     s3://your-bucket/
       ├── org-id-1/
       │   └── contracts/
       │       ├── 1234567890-contract1.pdf
       │       └── 1234567891-contract2.pdf
       └── org-id-2/
           └── contracts/
               └── 1234567892-contract3.pdf
     ```

2. **Test File Access**
   - Access a contract in the application
   - Verify file downloads correctly
   - Check file preview functionality

3. **Check Database**
   ```sql
   SELECT id, title, sourceFileUrl
   FROM "Contract"
   WHERE "sourceFileUrl" LIKE 'https://%'
   LIMIT 10;
   ```

### Step 5: Deploy to Production

Once verified, deploy with S3 configuration:

1. **Update Environment Variables** (Render/Production)

   ```bash
   STORAGE_TYPE=s3
   AWS_REGION=us-east-2
   AWS_ACCESS_KEY_ID=your-production-key
   AWS_SECRET_ACCESS_KEY=your-production-secret
   S3_BUCKET_NAME=subscore-contracts-production
   ```

2. **Deploy Backend**
   - Push code to production
   - Verify deployment succeeds
   - Check logs for S3 initialization message

3. **Test in Production**
   - Upload new contract
   - Verify it goes to S3 (not local storage)
   - Download/preview the contract
   - Delete a test contract

### Step 6: Cleanup Local Files (Optional)

After **confirming** everything works in production for at least 1 week:

```bash
# Create backup first
tar -czf uploads-backup-$(date +%Y%m%d).tar.gz ./uploads

# Move to archive location
mv ./uploads ./uploads-archive

# Or delete permanently (use with caution)
# rm -rf ./uploads
```

## Migration Script Options

### Migrate All Files

```bash
npm run migrate:s3
```

### Dry Run (No Changes)

```bash
npm run migrate:s3:dry-run
```

### Migrate Specific Organization

```bash
npm run migrate:s3 -- --org=<organization-id>
```

### Check Migration Status

```sql
-- Count contracts using local storage
SELECT COUNT(*) FROM "Contract"
WHERE "sourceFileUrl" NOT LIKE 'https://%';

-- Count contracts using S3
SELECT COUNT(*) FROM "Contract"
WHERE "sourceFileUrl" LIKE 'https://%';
```

## File Structure in S3

Files are organized by organization and timestamp:

```
s3://bucket-name/
  └── {organizationId}/
      └── contracts/
          └── {timestamp}-{sanitized-filename}.pdf
```

Example:

```
s3://subscore-contracts-production/
  └── 550e8400-e29b-41d4-a716-446655440000/
      └── contracts/
          ├── 1701234567890-construction-agreement.pdf
          ├── 1701234568901-supply-contract.pdf
          └── 1701234569012-service-agreement.pdf
```

Benefits:

- **Organization Isolation**: Easy to manage per-client storage
- **Timestamp Prefix**: Chronological ordering
- **Name Preservation**: Original filename preserved (sanitized)
- **Type Safety**: Clear /contracts/ folder for different file types

## S3 Access Patterns

### Direct Upload (Current)

1. User uploads file → Backend
2. Backend → S3 upload
3. S3 URL stored in database

### Presigned URLs (Future Optimization)

For large files, use presigned URLs:

```typescript
import { s3StorageService } from "./services/storage/s3StorageService";

// Generate upload URL (frontend uploads directly)
const uploadUrl = await s3StorageService.getPresignedUploadUrl(fileKey);

// Generate download URL (frontend downloads directly)
const downloadUrl = await s3StorageService.getPresignedDownloadUrl(
  fileKey,
  3600,
);
```

Benefits:

- Reduced backend load
- Faster uploads for users
- Lower bandwidth costs

## Troubleshooting

### Migration Fails: "File not found"

**Problem**: Local file referenced in database doesn't exist on disk.

**Solution**:

- Review which files are missing
- Either restore from backup or mark as skipped
- Investigate why files are missing (manual deletion, disk issue)

### Migration Fails: "Access Denied" (S3)

**Problem**: AWS credentials don't have S3 permissions.

**Solution**:

1. Verify AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY
2. Check IAM user has these permissions:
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
           "s3:ListBucket"
         ],
         "Resource": [
           "arn:aws:s3:::your-bucket-name",
           "arn:aws:s3:::your-bucket-name/*"
         ]
       }
     ]
   }
   ```

### Files Upload but Can't Be Downloaded

**Problem**: S3 bucket policy blocks public access.

**Solution**:

1. Use presigned URLs for downloads (recommended)
2. Or configure bucket policy to allow specific origins
3. Use CloudFront distribution for CDN + access control

### Large Files Timeout During Migration

**Problem**: Upload timeouts for files >100MB.

**Solution**:

1. Migrate large files separately
2. Increase timeout in migration script
3. Use multipart uploads for files >5GB

### Database Update Fails

**Problem**: S3 upload succeeds but database update fails.

**Solution**:

- Migration script will log the error
- Manually update database record:
  ```sql
  UPDATE "Contract"
  SET "sourceFileUrl" = 'https://bucket.s3.region.amazonaws.com/key'
  WHERE id = 'contract-id';
  ```

## Cost Estimation

### Storage Costs

- **S3 Standard**: $0.023/GB/month
- **Example**: 1000 contracts @ 1MB each = 1GB = **$0.023/month**
- **Annual**: **$0.28/year** for 1GB

### Request Costs

- **PUT/POST**: $0.005 per 1,000 requests
- **GET**: $0.0004 per 1,000 requests
- **Example**: 10,000 downloads/month = **$0.004/month**

### Total Estimated Cost

For typical usage (1,000 contracts, 10,000 downloads/month):

- **Monthly**: ~$0.03
- **Annual**: ~$0.36

**Conclusion**: S3 is extremely cost-effective for document storage.

## Best Practices

1. **Enable Versioning**: Protect against accidental deletions
2. **Enable Encryption**: Server-side encryption at rest (AES-256)
3. **Use Lifecycle Policies**: Archive old files to Glacier for cost savings
4. **Monitor Costs**: Set up billing alerts in AWS Console
5. **Backup Database**: Before migration, backup database
6. **Test Thoroughly**: Use dry-run and staging environment
7. **Gradual Rollout**: Migrate in batches if you have many files
8. **Keep Local Backups**: Don't delete local files immediately

## Security Considerations

### Bucket Policy

Restrict access to your application only:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::ACCOUNT-ID:user/subscore-backend"
      },
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": "arn:aws:s3:::bucket-name/*"
    }
  ]
}
```

### Encryption

Enable default encryption on bucket:

```bash
aws s3api put-bucket-encryption \
  --bucket your-bucket-name \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```

### Access Logs

Enable S3 access logging for audit trail:

```bash
aws s3api put-bucket-logging \
  --bucket your-bucket-name \
  --bucket-logging-status file://logging.json
```

## Additional Resources

- [AWS S3 Documentation](https://docs.aws.amazon.com/s3/)
- [S3 Pricing Calculator](https://calculator.aws/#/addService/S3)
- [S3 Best Practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security-best-practices.html)
- [CloudFront + S3 Setup](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/DownloadDistS3AndCustomOrigins.html)
