package hongxi.flutter.tv.ui

import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.FragmentActivity
import hongxi.flutter.tv.R

class LoginActivity : FragmentActivity() {
    private var loginForm: TvLoginForm? = null
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_login)
        findViewById<View>(R.id.btnCancel).setOnClickListener { finish() }
        loginForm = TvLoginForm(this, findViewById(R.id.tvLoginForm)) {
            setResult(RESULT_OK)
            finish()
        }
        findViewById<ViewGroup>(R.id.tvLoginForm).descendantFocusability =
            ViewGroup.FOCUS_AFTER_DESCENDANTS
    }

    override fun onStart() {
        super.onStart()
        loginForm?.start()
    }

    override fun onStop() {
        loginForm?.stop()
        super.onStop()
    }
}
