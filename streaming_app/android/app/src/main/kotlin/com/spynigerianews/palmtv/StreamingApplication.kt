package com.spynigerianews.palmtv

import android.app.Application
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.webkit.WebView
import android.webkit.WebViewClient

class StreamingApplication : Application() {
    override fun onCreate() {
        super.onCreate()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val processName = Application.getProcessName()
            if (packageName != processName) {
                WebView.setDataDirectorySuffix(processName)
            }
        }

        warmUpWebView()
    }

    private fun warmUpWebView() {
        Handler(Looper.getMainLooper()).post {
            // #region agent log
            val startMs = System.currentTimeMillis()
            Log.i(TAG, "AGENT_LOG {\"sessionId\":\"99e88a\",\"hypothesisId\":\"B\",\"message\":\"webview_warmup_start\",\"timestamp\":$startMs}")
            // #endregion
            try {
                val webView = WebView(applicationContext)
                webView.settings.javaScriptEnabled = true
                webView.settings.domStorageEnabled = true
                webView.webViewClient = object : WebViewClient() {
                    override fun onPageFinished(view: WebView?, url: String?) {
                        // #region agent log
                        val doneMs = System.currentTimeMillis()
                        Log.i(TAG, "AGENT_LOG {\"sessionId\":\"99e88a\",\"hypothesisId\":\"B\",\"message\":\"webview_warmup_finished\",\"data\":{\"elapsedMs\":${doneMs - startMs}},\"timestamp\":$doneMs}")
                        // #endregion
                        Handler(Looper.getMainLooper()).postDelayed({
                            try {
                                webView.destroy()
                            } catch (_: Exception) {
                            }
                        }, 500)
                    }
                }
                webView.loadUrl("about:blank")
            } catch (e: Exception) {
                Log.e(TAG, "WebView warmup failed: ${e.message}", e)
            }
        }
    }

    companion object {
        private const val TAG = "StreamingApplication"
    }
}
