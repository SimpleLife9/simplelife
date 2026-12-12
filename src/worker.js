const STT_CPP_MODEL_ROUTE = "/__stt-whisper/";
const STT_VENDOR_ASSETS = new Set([
  "/vendor/whisper-wasm/0.1.1/index.es.js",
  "/vendor/whisper-wasm/0.1.1/libmain-D9-QM3iM.mjs",
]);
const STT_CPP_MODEL_REVISION = "0b364b566045a405be7225ee1e415a073e04da77";
const STT_CPP_MODEL_PREFIX = "ggerganov/whisper.cpp/resolve/" + STT_CPP_MODEL_REVISION + "/";
const STT_CPP_MODEL_FILE = "ggml-tiny-q5_1.bin";
const STT_UPSTREAM_HOSTS = new Set([
  "huggingface.co",
  "hf.co",
  "cas-server.xethub.hf.co",
  "cas-server.xethub-eu.hf.co",
  "transfer.xethub.hf.co",
  "transfer.xethub-eu.hf.co",
  "us.aws.cdn.hf.co",
  "us.gcp.cdn.hf.co",
  "cdn-lfs-us-1.hf.co",
  "cdn-lfs-eu-1.hf.co",
  "cdn-lfs.huggingface.co",
  "cas-bridge.xethub.hf.co",
]);

function sttProxyError(status, message) {
  return new Response(message, {
    status,
    headers: {
      "Cache-Control": "no-store",
      "Content-Type": "text/plain; charset=utf-8",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

// This route streams one public, immutable model file. It never accepts audio,
// arbitrary repository paths, mutable revisions, or write requests.
export async function proxyWhisperCppModelFile(request, upstreamFetch = fetch) {
  const url = new URL(request.url);
  if (!url.pathname.startsWith(STT_CPP_MODEL_ROUTE)) return null;
  if (request.method !== "GET" && request.method !== "HEAD") {
    return sttProxyError(405, "STT_MODEL_METHOD_NOT_ALLOWED");
  }
  if (url.search) return sttProxyError(400, "STT_MODEL_QUERY_NOT_ALLOWED");

  let relativePath;
  try {
    relativePath = decodeURIComponent(url.pathname.slice(STT_CPP_MODEL_ROUTE.length));
  } catch {
    return sttProxyError(400, "STT_MODEL_PATH_INVALID");
  }
  if (relativePath !== STT_CPP_MODEL_PREFIX + STT_CPP_MODEL_FILE) {
    return sttProxyError(404, "STT_MODEL_FILE_NOT_ALLOWED");
  }

  const upstreamUrl = new URL(
    STT_CPP_MODEL_PREFIX + STT_CPP_MODEL_FILE,
    "https://huggingface.co/",
  );
  const upstreamHeaders = new Headers();
  for (const name of ["range", "if-range", "if-none-match", "if-modified-since"]) {
    const value = request.headers.get(name);
    if (value) upstreamHeaders.set(name, value);
  }

  let upstream;
  try {
    upstream = await upstreamFetch(upstreamUrl, {
      method: request.method,
      headers: upstreamHeaders,
      redirect: "follow",
      cf: { cacheEverything: true, cacheTtl: 86400 },
    });
  } catch {
    return sttProxyError(502, "STT_MODEL_UPSTREAM_UNAVAILABLE");
  }

  const finalUrl = upstream.url ? new URL(upstream.url) : upstreamUrl;
  if (!STT_UPSTREAM_HOSTS.has(finalUrl.hostname)) {
    return sttProxyError(502, "STT_MODEL_UPSTREAM_HOST_REJECTED");
  }
  if (!upstream.ok && upstream.status !== 206 && upstream.status !== 304) {
    return sttProxyError(upstream.status, "STT_MODEL_UPSTREAM_HTTP_" + upstream.status);
  }

  const headers = new Headers(upstream.headers);
  headers.delete("set-cookie");
  headers.set("Cache-Control", "public, max-age=31536000, immutable");
  headers.set("X-Content-Type-Options", "nosniff");
  return new Response(upstream.body, {
    status: upstream.status,
    statusText: upstream.statusText,
    headers,
  });
}

export default {
  async fetch(request, env) {
    const modelResponse = await proxyWhisperCppModelFile(request);
    if (modelResponse) return modelResponse;

    const response = await env.ASSETS.fetch(request);
    const url = new URL(request.url);

    // Only the dedicated, stateless authorization bridge may keep a
    // cross-origin popup opener. Never relax the app or STT lab isolation.
    if (["/sl11-connect","/sl11-connect.html","/sl11-connect.mjs","/sl11-connect.css","/sl11-window.mjs"].includes(url.pathname)) {
      const headers = new Headers(response.headers);
      headers.set("Cache-Control","no-store");
      headers.set("Referrer-Policy","no-referrer");
      if (["/sl11-connect","/sl11-connect.html"].includes(url.pathname)) {
        headers.set("Cross-Origin-Opener-Policy","same-origin-allow-popups");
        headers.set("Cross-Origin-Embedder-Policy","unsafe-none");
        headers.set("Content-Security-Policy","default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'");
      }
      return new Response(response.body,{status:response.status,statusText:response.statusText,headers});
    }

    if (url.pathname === "/preview-provenance.json") {
      const headers = new Headers(response.headers);
      headers.set("Cache-Control", "no-store");
      return new Response(response.body, {status: response.status,statusText: response.statusText,headers});
    }

    const isBrowserNavigation = request.headers.get("sec-fetch-mode") === "navigate"
      || request.mode === "navigate";
    const isAppNavigation = request.method === "GET"
      && isBrowserNavigation
      && response.ok;
    const isHashedBuildAsset = request.method === "GET"
      && url.pathname.startsWith("/assets/")
      && response.ok;
    const isSttLabDocument = request.method === "GET"
      && response.ok
      && (url.pathname === "/experiments/stt-local"
        || url.pathname === "/experiments/stt-local/"
        || url.pathname === "/experiments/stt-local/index.html");
    const isSttLabAsset = request.method === "GET"
      && response.ok
      && (isSttLabDocument
        || url.pathname === "/experiments/stt-local/app.js");
    const isSttVendorAsset = request.method === "GET"
      && response.ok
      && STT_VENDOR_ASSETS.has(url.pathname);

    if (!isAppNavigation && !isHashedBuildAsset && !isSttLabAsset && !isSttVendorAsset) return response;

    const headers = new Headers(response.headers);
    if (isSttLabAsset) {
      // Stable lab HTML and controller script must refresh between Preview revisions.
      headers.set("Cache-Control", "no-store");
    } else if (isAppNavigation) {
      headers.set("Cache-Control", "no-store");
    } else {
      headers.set("Cache-Control", "public, max-age=31536000, immutable");
    }
    if (isSttVendorAsset) {
      headers.set("Content-Type", "text/javascript; charset=utf-8");
      headers.set("X-Content-Type-Options", "nosniff");
      // A module Worker created by the cross-origin-isolated lab must opt in
      // to COEP itself; otherwise Chromium blocks its initialization with
      // net::ERR_BLOCKED_BY_RESPONSE before the WASM pthread can start.
      headers.set("Cross-Origin-Embedder-Policy", "credentialless");
      headers.set("Cross-Origin-Resource-Policy", "same-origin");
    }

    // The isolated STT lab can be opened directly or precached by the service
    // worker using a non-navigation GET. _headers alone is not consistently
    // applied to Worker asset responses, so set isolation here on every HTML
    // document response, including the copy later served from Cache Storage.
    if (isAppNavigation || isSttLabDocument) {
      headers.set("Cross-Origin-Opener-Policy", "same-origin");
      headers.set("Cross-Origin-Embedder-Policy", "credentialless");
    }

    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers,
    });
  },
};
