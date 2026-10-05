package com.vectorlabs.vectorlab

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout

/** Telegram phone login in this app's own WebView.
 * Cookies are wiped first so Chrome cannot hand back the last account.
 */
class FreshTelegramLoginActivity : Activity() {
    private var webView: WebView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val url = intent.getStringExtra(EXTRA_URL)
        if (url.isNullOrBlank()) {
            finish()
            return
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.BLACK)
        }
        val bar = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            val close = ImageButton(this@FreshTelegramLoginActivity).apply {
                setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
                setBackgroundColor(Color.TRANSPARENT)
                setColorFilter(Color.WHITE)
                contentDescription = "Close"
                setOnClickListener { finish() }
            }
            addView(
                close,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    Gravity.START or Gravity.CENTER_VERTICAL,
                ),
            )
        }
        val web = WebView(this)
        web.setBackgroundColor(Color.BLACK)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.settings.userAgentString =
            "Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest,
            ): Boolean = handoff(request.url.toString())

            @Deprecated("Legacy WebView callback")
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
                handoff(url)
        }
        root.addView(
            bar,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                (48 * resources.displayMetrics.density).toInt(),
            ),
        )
        root.addView(
            web,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ),
        )
        setContentView(root)
        webView = web

        val cookies = CookieManager.getInstance()
        cookies.setAcceptCookie(true)
        cookies.setAcceptThirdPartyCookies(web, true)
        cookies.removeAllCookies {
            cookies.flush()
            web.loadUrl(url)
        }
    }

    private fun handoff(url: String): Boolean {
        val uri = Uri.parse(url)
        if (uri.scheme == "vectorlab" && uri.host == "auth-callback") {
            startActivity(
                Intent(Intent.ACTION_VIEW, uri).setPackage(packageName),
            )
            finish()
            return true
        }
        if (uri.scheme == "intent") {
            try {
                val parsed = Intent.parseUri(url, Intent.URI_INTENT_SCHEME)
                val data = parsed.data
                if (data != null && data.scheme == "vectorlab") {
                    startActivity(
                        Intent(Intent.ACTION_VIEW, data).setPackage(packageName),
                    )
                    finish()
                    return true
                }
            } catch (_: Exception) {
            }
        }
        return false
    }

    override fun onDestroy() {
        webView?.destroy()
        webView = null
        super.onDestroy()
    }

    companion object {
        const val EXTRA_URL = "url"
    }
}
