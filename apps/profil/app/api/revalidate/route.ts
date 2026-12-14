import { createHash, timingSafeEqual } from 'node:crypto'
import { NextRequest, NextResponse } from 'next/server'
import { revalidatePath } from 'next/cache'

const REVALIDATE_SECRET = process.env.REVALIDATE_SECRET ?? ''

// The secret travels in a header, not in the URL, so it does not end up in
// access logs. Both sides are hashed first so the comparison takes the same
// time whatever was sent.
function isValidSecret(candidate: string | null) {
  if (!REVALIDATE_SECRET || !candidate) return false
  const expected = createHash('sha256').update(REVALIDATE_SECRET).digest()
  const received = createHash('sha256').update(candidate).digest()
  return timingSafeEqual(expected, received)
}

export async function POST(request: NextRequest) {
  if (!isValidSecret(request.headers.get('x-revalidate-secret'))) {
    return NextResponse.json({ message: 'Geçersiz token.' }, { status: 401 })
  }

  revalidatePath('/', 'layout')

  return NextResponse.json({ revalidated: true })
}
