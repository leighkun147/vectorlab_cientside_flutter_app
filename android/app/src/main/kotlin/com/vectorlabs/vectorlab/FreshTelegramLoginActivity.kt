package com.vectorlabs.vectorlab

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView

/** Telegram phone login in this app's own WebView.
 * Cookies are wiped first so Chrome cannot hand back the last account.
 * The page is Telegram's full phone form, not the embed button.
 */
class FreshTelegramLoginActivity : Activity() {
    private var webView: WebView? = null
    private var started = false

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
        val status = TextView(this).apply {
            setTextColor(Color.parseColor("#FF9500"))
            textSize = 13f
            gravity = Gravity.CENTER
            setPadding(32, 8, 32, 8)
            text = "Opening Telegram login…"
        }
        val web = WebView(this)
        web.setBackgroundColor(Color.BLACK)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.settings.javaScriptCanOpenWindowsAutomatically = true
        web.settings.setSupportMultipleWindows(false)
        web.settings.loadsImagesAutomatically = true
        // A WebView token ("wv") makes Telegram refuse the phone form.
        web.settings.userAgentString =
            "Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"
        web.webChromeClient = WebChromeClient()
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest,
            ): Boolean = handoff(request.url)

            @Deprecated("Legacy WebView callback")
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean =
                handoff(Uri.parse(url))

            override fun onPageFinished(view: WebView?, url: String?) {
                status.text = ""
            }

            override fun onReceivedError(
                view: WebView,
                request: WebResourceRequest,
                error: WebResourceError,
            ) {
                if (request.isForMainFrame) {
                    status.text = "Could not open Telegram login. Check the connection and try again."
                }
            }
        }
        root.addView(
            bar,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                (48 * resources.displayMetrics.density).toInt(),
            ),
        )
        root.addView(
            status,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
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
            if (started) return@removeAllCookies
            started = true
            cookies.flush()
            web.loadUrl(url)
        }
        // Some devices never call the cookie callback. Load anyway.
        web.postDelayed({
            if (started) return@postDelayed
            started = true
            web.loadUrl(url)
        }, 700)
    }

    private fun handoff(uri: Uri): Boolean {
        val scheme = uri.scheme ?: return false
        if (scheme == "vectorlab" && uri.host == "auth-callback") {
            startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage(packageName))
            finish()
            return true
        }
        if (scheme == "tg" || scheme == "telegram") {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri))
            } catch (_: Exception) {
            }
            return true
        }
        if (scheme == "intent") {
            try {
                val parsed = Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME)
                val data = parsed.data
                if (data != null && data.scheme == "vectorlab") {
                    startActivity(Intent(Intent.ACTION_VIEW, data).setPackage(packageName))
                    finish()
                    return true
                }
                if (data != null && (data.scheme == "tg" || data.scheme == "telegram")) {
                    startActivity(Intent(Intent.ACTION_VIEW, data))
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
