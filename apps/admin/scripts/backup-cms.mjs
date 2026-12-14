// Prints every CMS document stored in the bucket as one JSON object on
// stdout: { takenAt, documents: { "<key>": "<raw text>" } }.
// Run inside the admin container, which already has the storage settings.
import { GetObjectCommand, ListObjectsV2Command, S3Client } from '@aws-sdk/client-s3'

const accountId = (process.env.R2_ACCOUNT_ID ?? '').trim()
const bucket = (process.env.R2_BUCKET_NAME ?? '').trim()
const accessKeyId = (process.env.R2_ACCESS_KEY_ID ?? '').trim()
const secretAccessKey = (process.env.R2_SECRET_ACCESS_KEY ?? '').trim()

if (!accountId || !bucket || !accessKeyId || !secretAccessKey) {
  console.error('storage settings are missing')
  process.exit(1)
}

const client = new S3Client({
  region: 'auto',
  endpoint: `https://${accountId}.r2.cloudflarestorage.com`,
  credentials: { accessKeyId, secretAccessKey },
})

const documents = {}
let token
do {
  const page = await client.send(
    new ListObjectsV2Command({ Bucket: bucket, Prefix: '_cms/', ContinuationToken: token }),
  )
  for (const entry of page.Contents ?? []) {
    const object = await client.send(new GetObjectCommand({ Bucket: bucket, Key: entry.Key }))
    documents[entry.Key] = await object.Body.transformToString('utf-8')
  }
  token = page.IsTruncated ? page.NextContinuationToken : undefined
} while (token)

if (Object.keys(documents).length === 0) {
  console.error('no CMS documents found')
  process.exit(1)
}

process.stdout.write(JSON.stringify({ takenAt: new Date().toISOString(), documents }))
