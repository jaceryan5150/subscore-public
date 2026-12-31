# Sentry Error Tracking Setup

This guide explains how to configure Sentry for error tracking and performance monitoring in the SUBSCORE backend.

## Why Sentry?

Sentry provides:

- **Real-time Error Tracking**: Capture and alert on production errors
- **Performance Monitoring**: Track slow database queries, API calls, and transactions
- **User Context**: See which users are affected by errors
- **Release Tracking**: Monitor error rates across deployments
- **Source Maps**: Get readable stack traces from production code

## Setup Steps

### 1. Create a Sentry Account

1. Go to [https://sentry.io](https://sentry.io)
2. Sign up for a free account (100k events/month free)
3. Create a new project
   - Platform: **Node.js**
   - Project name: **subscore-backend**

### 2. Get Your DSN

After creating the project, Sentry will provide a **DSN** (Data Source Name). It looks like:

```
https://[key]@[organizationId].ingest.sentry.io/[projectId]
```

### 3. Configure Environment Variables

Add the following to your `.env` file:

```bash
# Sentry Configuration
SENTRY_DSN=https://your-dsn-here@sentry.io/your-project-id
SENTRY_ENVIRONMENT=production  # or development, staging, etc.
SENTRY_RELEASE=subscore-backend@1.0.0  # Optional: track releases
```

### 4. Environment-Specific Configuration

**Development**:

```bash
# .env.development
SENTRY_DSN=  # Leave empty or use development project
SENTRY_ENVIRONMENT=development
```

**Staging**:

```bash
# .env.staging
SENTRY_DSN=https://your-staging-dsn@sentry.io/staging-project
SENTRY_ENVIRONMENT=staging
```

**Production**:

```bash
# .env.production
SENTRY_DSN=https://your-production-dsn@sentry.io/production-project
SENTRY_ENVIRONMENT=production
SENTRY_RELEASE=subscore-backend@${GIT_SHA}  # Automatic versioning
```

## Features Enabled

### 1. Automatic Error Capture

All unhandled errors are automatically captured with:

- Full stack traces
- Request context (URL, method, headers)
- User information (if authenticated)
- Environment details

### 2. Performance Monitoring

Tracks:

- **HTTP Requests**: Response times for all API endpoints
- **Database Queries**: Slow Prisma queries
- **External API Calls**: OpenAI, AWS S3, Redis latency

Sample rate:

- **Development**: 100% of transactions
- **Production**: 10% of transactions (to reduce costs)

### 3. User Context

When users are authenticated, errors include:

- User ID
- Email
- Organization ID

This helps identify which users are affected by issues.

### 4. Error Filtering

Automatically filters out:

- **4xx Client Errors**: Validation errors, bad requests (not bugs)
- **Test Environment**: No errors sent during testing

### 5. Breadcrumbs

Sentry automatically captures:

- Database queries
- HTTP requests
- Console logs
- Navigation events

## Manual Error Capture

### Capture Exceptions

```typescript
import { captureException } from "./config/sentry";

try {
  await riskyOperation();
} catch (error) {
  captureException(error as Error, {
    contractId,
    analysisId,
    operation: "clause-analysis",
  });
  throw error;
}
```

### Capture Messages

```typescript
import { captureMessage } from "./config/sentry";

captureMessage("Unusual behavior detected", "warning");
```

### Add Breadcrumbs

```typescript
import { addBreadcrumb } from "./config/sentry";

addBreadcrumb("Starting contract analysis", {
  contractId,
  userId,
});
```

### Performance Transactions

```typescript
import { startTransaction } from "./config/sentry";

const transaction = startTransaction("analyze-contract", "task");

try {
  // Do work...
  transaction.setStatus("ok");
} catch (error) {
  transaction.setStatus("internal_error");
  throw error;
} finally {
  transaction.finish();
}
```

## Sentry Dashboard

### Key Metrics to Monitor

1. **Error Rate**: Errors per minute/hour
2. **User Impact**: Number of unique users affected
3. **Transaction Performance**: P50, P75, P95 response times
4. **Release Health**: Error rate per deployment

### Alerts

Configure alerts for:

- **High Error Rate**: >10 errors in 5 minutes
- **New Errors**: First occurrence of new error types
- **Performance Degradation**: P95 latency >5 seconds
- **User Impact**: >100 users affected

### Releases

Track deployments:

```bash
# During deployment
export SENTRY_RELEASE="subscore-backend@$(git rev-parse --short HEAD)"

# Optional: Create release in Sentry
npx @sentry/cli releases new $SENTRY_RELEASE
npx @sentry/cli releases set-commits $SENTRY_RELEASE --auto
npx @sentry/cli releases finalize $SENTRY_RELEASE
```

## Testing Sentry Integration

### Test Error Capture

Create a test endpoint (remove in production):

```typescript
app.get("/api/sentry-test", (req, res) => {
  throw new Error("Sentry test error");
});
```

Visit `/api/sentry-test` and check Sentry dashboard for the error.

### Test Performance Monitoring

Check Sentry Performance tab to see:

- `/api/contracts` endpoint latency
- Database query performance
- External API call times

## Best Practices

1. **Set SENTRY_DSN only in production** to avoid development noise
2. **Use different projects** for staging and production
3. **Enable source maps** for readable stack traces
4. **Configure releases** to track which deployment introduced errors
5. **Set up alerts** for critical errors
6. **Review errors weekly** and fix high-impact issues
7. **Use breadcrumbs** liberally to aid debugging

## Cost Management

Sentry pricing is based on:

- **Events**: Errors and transactions
- **Replays**: Session recordings (not enabled)

To reduce costs:

- Use **10% sampling rate** in production (already configured)
- Filter out **4xx errors** (already configured)
- Set **monthly quotas** in Sentry project settings
- Archive old issues after fixing

## Troubleshooting

### Sentry Not Capturing Errors

1. Check SENTRY_DSN is set correctly
2. Verify environment is not "test"
3. Check Sentry project quota hasn't been exceeded
4. Look for console logs: "[Sentry] Initialized successfully"

### Too Many Events

1. Reduce `tracesSampleRate` to 0.05 (5%)
2. Add more error filters in `beforeSend`
3. Set rate limits in Sentry project settings

### Missing User Context

1. Ensure user is authenticated before error occurs
2. Check `setUser()` is called in auth middleware
3. Verify JWT payload contains userId, email, organizationId

## Additional Resources

- [Sentry Node.js Docs](https://docs.sentry.io/platforms/node/)
- [Sentry Express Integration](https://docs.sentry.io/platforms/node/guides/express/)
- [Performance Monitoring](https://docs.sentry.io/platforms/node/performance/)
- [Sentry CLI](https://docs.sentry.io/product/cli/)
