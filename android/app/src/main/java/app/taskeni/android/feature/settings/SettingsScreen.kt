package app.taskeni.android.feature.settings

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import app.taskeni.android.designsystem.Appearance

/** Stub: replaced by the feature build. */
@Composable
fun SettingsScreen(onSignOut: () -> Unit, onAppearance: (Appearance) -> Unit) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("Settings") }
}

@Composable
fun SettingsPageScreen(page: String, onSignOut: () -> Unit, onAppearance: (Appearance) -> Unit) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("Settings: $page") }
}
