package app.taskeni.android.feature.task

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier

/** Stub: replaced by the feature build. */
@Composable
fun TaskScreen(taskId: String) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("Task $taskId") }
}

/** Shown in the detail pane on wide windows before a task is picked. */
@Composable
fun TaskPlaceholder() {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text("Pick a task") }
}
