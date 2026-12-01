package com.faltcalt.downloader.engine

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONTokener
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Loads a TikTok page in an off-screen WebView, i.e. as a normal browser would, so TikTok's
 * own scripts run (including its browser check), then reads the page's embedded post data.
 * Used only when a plain HTTP request gets the check page instead of the post.
 */
object TikTokWebViewFetcher {
    // Desktop UA: the mobile layout ("reflow") does not embed webapp.video-detail.
    private const val DESKTOP_UA =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
    private const val READ_DATA_JS = """
        (function() {
          var el = document.getElementById('__UNIVERSAL_DATA_FOR_REHYDRATION__');
          if (!el) return null;
          var text = el.textContent;
          return text.indexOf('webapp.video-detail') >= 0 ? text : null;
        })()
    """

    /** Returns the raw `__UNIVERSAL_DATA_FOR_REHYDRATION__` JSON, or null on timeout. Call off the main thread. */
    @SuppressLint("SetJavaScriptEnabled")
    fun fetchRehydrationJson(context: Context, url: String, timeoutMs: Long = 30_000): String? {
        check(Looper.myLooper() != Looper.getMainLooper()) { "WebView fetch must not block the main thread" }
        val main = Handler(Looper.getMainLooper())
        val done = AtomicBoolean(false)
        val latch = CountDownLatch(1)
        var result: String? = null
        var webView: WebView? = null

        main.post {
            val view = WebView(context.applicationContext)
            webView = view
            view.settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                userAgentString = DESKTOP_UA
                blockNetworkImage = true
                mediaPlaybackRequiresUserGesture = true
            }
            view.webViewClient = WebViewClient()
            val poll = object : Runnable {
                override fun run() {
                    if (done.get()) return
                    view.evaluateJavascript(READ_DATA_JS) { value ->
                        // evaluateJavascript hands back a JSON-encoded string literal (or "null").
                        val json = runCatching { JSONTokener(value).nextValue() as? String }.getOrNull()
                        if (!json.isNullOrEmpty() && done.compareAndSet(false, true)) {
                            result = json
                            latch.countDown()
                        } else if (!done.get()) {
                            main.postDelayed(this, 700)
                        }
                    }
                }
            }
            view.loadUrl(url)
            main.postDelayed(poll, 1_500)
        }

        latch.await(timeoutMs, TimeUnit.MILLISECONDS)
        done.set(true)
        main.post {
            webView?.apply {
                stopLoading()
                destroy()
            }
        }
        return result
    }
}
