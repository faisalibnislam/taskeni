package app.taskeni.android.session

import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Browser sign-in callbacks (`taskeni://auth-callback?code=…`, `taskeni://integration-done`), handed from
 * the activity to whichever screen is waiting. The last one is kept until consumed, so a screen that
 * resumes after the browser closes still sees it.
 */
@Singleton
class OAuthCallbacks @Inject constructor() {
    private val _latest = MutableStateFlow<Uri?>(null)
    val latest: StateFlow<Uri?> = _latest.asStateFlow()
    fun deliver(uri: Uri) { _latest.value = uri }
    fun consume() { _latest.value = null }
}
