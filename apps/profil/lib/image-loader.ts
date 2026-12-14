'use client'

// next/image loader: sends every raster image through the resizing service,
// which picks AVIF/WebP from the browser's Accept header and caches the result.
// The service only accepts the widths next/image generates and the source
// hosts listed here, so anything else is served from its original URL.

const IMAGE_SERVICE_ORIGIN = 'https://img.mastersteelhouse.com'
const SITE_ORIGIN = 'https://profil.mastersteelhouse.com'

const RESIZABLE_HOSTS = new Set([
  'www.mastersteelhouse.com',
  'profil.mastersteelhouse.com',
  'cdn.mastersteelhouse.com',
  'pub-d48ad607846349fc992b42968ced0d17.r2.dev',
])

const PASSTHROUGH_EXTENSION = /\.(svg|gif)($|[?#])/i

type LoaderParams = {
  src: string
  width: number
  quality?: number
}

export default function imageLoader({ src, width }: LoaderParams): string {
  if (process.env.NODE_ENV === 'development') return src
  if (PASSTHROUGH_EXTENSION.test(src)) return src

  const absolute = src.startsWith('/') && !src.startsWith('//') ? `${SITE_ORIGIN}${src}` : src

  let url: URL
  try {
    url = new URL(absolute)
  } catch {
    return src
  }

  if (url.protocol !== 'https:' || !RESIZABLE_HOSTS.has(url.hostname)) return src

  return `${IMAGE_SERVICE_ORIGIN}/_/w:${width}/plain/${encodeURIComponent(url.href)}`
}
