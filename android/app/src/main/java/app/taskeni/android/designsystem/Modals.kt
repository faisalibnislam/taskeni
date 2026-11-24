package app.taskeni.android.designsystem

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDefaults
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DatePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerDefaults
import androidx.compose.material3.TimePickerDialog
import androidx.compose.material3.TimePickerState
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.window.core.layout.WindowSizeClass
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/*
 * Every dialog and sheet in the app goes through these, so they all look alike (Material 3):
 *
 * - TaskeniDialog / TaskeniConfirmDialog / TaskeniAlert: confirmations and short choices. Title in
 *   titleLarge Regular, supporting text bodyMedium in the secondary colour, text buttons at the bottom
 *   end with the confirming action last (destructive ones in the danger colour).
 * - TaskeniSheet: pickers and longer forms. A bottom sheet (drag handle, 28dp top corners, insets and
 *   the keyboard handled by the sheet) on compact windows; a centred dialog of bounded width on
 *   medium and wider windows (foldables, tablets, Chromebooks, desktop windows), never a stretched sheet.
 * - TaskeniDatePickerDialog / TaskeniTimePickerDialog / DateThenTimeDialog: Material's pickers with
 *   the same container, title and buttons.
 */

/** Sizes and spacing shared by every modal (Material 3: 24dp padding, 28dp corners). */
object ModalTokens {
    val corner = 28.dp
    val dialogShape = RoundedCornerShape(corner)
    val sheetShape = RoundedCornerShape(topStart = corner, topEnd = corner)
    /** Space around a dialog's content and on the sides of a sheet's title. */
    val padding = 24.dp
    /** Between the title (and its supporting text) and the content. */
    val titleGap = 16.dp
    /** Before the action buttons. */
    val actionsGap = 24.dp
    /** Between action buttons. */
    val buttonGap = 8.dp
    val dialogMinWidth = 280.dp
    /** Space a dialog keeps from the window's sides on phones. */
    val dialogMargin = 40.dp
    /** A sheet shown as a dialog on wide windows: never narrower or wider than this. */
    val wideMinWidth = 360.dp
    val wideMaxWidth = 560.dp
    /** A sheet-as-dialog never takes more than this share of the window's height. */
    const val wideMaxHeightFraction = 0.86f
}

/** The container colour of every dialog, sheet and picker. */
val modalContainer: Color @Composable get() = TaskeniTheme.colors.surface

/** Whether modals show as centred dialogs (medium width and up) rather than bottom sheets. */
@Composable
fun modalsAsDialogs(): Boolean =
    currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)

/** A modal's title: titleLarge, Regular (Material's default weight), sentence case. */
@Composable
fun ModalTitle(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.titleLarge, color = TaskeniTheme.colors.ink, modifier = modifier.semantics { heading() })
}

/** Supporting text under a title or above a dialog's content: bodyMedium, secondary colour. */
@Composable
fun ModalSupportingText(text: String, modifier: Modifier = Modifier, color: Color = TaskeniTheme.colors.secondary) {
    Text(text, style = MaterialTheme.typography.bodyMedium, color = color, modifier = modifier)
}

/** A text button for a modal's actions; [destructive] uses the danger colour (never a filled red button). */
@Composable
fun ModalButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, destructive: Boolean = false) {
    TextButton(onClick = onClick, enabled = enabled, modifier = modifier) {
        Text(text, color = if (destructive && enabled) TaskeniTheme.colors.danger else Color.Unspecified)
    }
}

/**
 * Focuses a modal's first field as it opens, so the keyboard comes up with it. Skipped in previews and
 * screenshot tests (LocalInspectionMode, [LocalInlineModals]), where a blinking cursor never lets the frame settle.
 */
@Composable
fun rememberModalFocus(): FocusRequester {
    val focus = remember { FocusRequester() }
    val preview = LocalInspectionMode.current || LocalInlineModals.current
    LaunchedEffect(focus) { if (!preview) runCatching { focus.requestFocus() } }
    return focus
}

// ---- Dialogs ----

/**
 * Test and preview seam: dialogs draw in place over a scrim instead of in their own window. Robolectric
 * never lets a text field inside a dialog window settle, so screenshot tests turn this on.
 */
val LocalInlineModals = staticCompositionLocalOf { false }

/**
 * A Material 3 dialog: [title], optional [message] (supporting text) and [content], then
 * [dismissButton] and [confirmButton] at the bottom end. 24dp padding, 16dp under the title, 24dp
 * before the buttons, 8dp between them, 28dp corners, 280–560dp wide. Dismisses on outside tap and
 * back unless [properties] say otherwise.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun TaskeniDialog(
    onDismissRequest: () -> Unit,
    title: String,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    message: String? = null,
    icon: String? = null,
    properties: DialogProperties = DialogProperties(),
    content: (@Composable ColumnScope.() -> Unit)? = null,
) {
    val card = @Composable {
        DialogCard(title, confirmButton, modifier, dismissButton, message, icon, content)
    }
    if (LocalInlineModals.current) {
        Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.scrim.copy(alpha = 0.32f)), contentAlignment = Alignment.Center) {
            card()
        }
    } else {
        // Sized here rather than by the platform, so dialogs are 280–560dp with 40dp margins on every device.
        BasicAlertDialog(
            onDismissRequest = onDismissRequest,
            properties = DialogProperties(
                dismissOnBackPress = properties.dismissOnBackPress,
                dismissOnClickOutside = properties.dismissOnClickOutside,
                securePolicy = properties.securePolicy,
                usePlatformDefaultWidth = false,
            ),
        ) { card() }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DialogCard(
    title: String,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier,
    dismissButton: (@Composable () -> Unit)?,
    message: String?,
    icon: String?,
    content: (@Composable ColumnScope.() -> Unit)?,
) {
    val colors = TaskeniTheme.colors
    Surface(
        modifier = modifier.width(modalWidth(ModalTokens.dialogMinWidth, ModalTokens.wideMaxWidth, margin = ModalTokens.dialogMargin)),
        shape = ModalTokens.dialogShape,
        color = modalContainer,
        contentColor = colors.ink,
        tonalElevation = 0.dp,
        shadowElevation = 6.dp,
    ) {
        Column(Modifier.padding(ModalTokens.padding)) {
            if (icon != null) {
                Box(Modifier.fillMaxWidth().padding(bottom = ModalTokens.titleGap), contentAlignment = Alignment.Center) {
                    LucideIcon(icon, null, tint = colors.secondary, size = 24.dp)
                }
            }
            ModalTitle(title, Modifier.align(if (icon != null) Alignment.CenterHorizontally else Alignment.Start))
            if (message != null || content != null) {
                Column(
                    Modifier.weight(1f, fill = false).padding(top = ModalTokens.titleGap).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(ModalTokens.titleGap),
                ) {
                    message?.let { ModalSupportingText(it) }
                    content?.invoke(this)
                }
            }
            FlowRow(
                Modifier.fillMaxWidth().padding(top = ModalTokens.actionsGap),
                horizontalArrangement = Arrangement.spacedBy(ModalTokens.buttonGap, Alignment.End),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                dismissButton?.invoke()
                confirmButton()
            }
        }
    }
}

/**
 * "Sign out of Taskeni on this device?": a question, an optional explanation, Cancel and the
 * confirming action (in the danger colour when [destructive]). Confirming closes the dialog first.
 */
@Composable
fun TaskeniConfirmDialog(
    title: String,
    confirm: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    message: String? = null,
    destructive: Boolean = false,
    dismiss: String = "Cancel",
    icon: String? = null,
) {
    TaskeniDialog(
        onDismissRequest = onDismiss,
        title = title,
        message = message,
        icon = icon,
        confirmButton = { ModalButton(confirm, onClick = { onDismiss(); onConfirm() }, destructive = destructive) },
        dismissButton = { ModalButton(dismiss, onClick = onDismiss) },
    )
}

/** Something went wrong: a title, what happened, and OK. */
@Composable
fun TaskeniAlert(title: String, message: String, onDismiss: () -> Unit, button: String = "OK") {
    TaskeniDialog(
        onDismissRequest = onDismiss,
        title = title,
        message = message,
        confirmButton = { ModalButton(button, onClick = onDismiss) },
    )
}

// ---- Sheets ----

/**
 * A picker or form: a bottom sheet on compact windows, a centred dialog (360–560dp wide, at most
 * 86% of the window's height) on wider ones.
 *
 * [title] and [supportingText] sit at the top with an optional [headerAction] (such as Clear all) at
 * the end; [actions] are text buttons at the bottom end, the confirming action last. The content
 * scrolls between them (give a `LazyColumn` or a `verticalScroll` column). With neither a title nor
 * actions the content is shown bare and brings its own (quick add). [fillHeight] makes the
 * phone sheet full height (long forms with the keyboard up). [confirmDismiss] can refuse a swipe,
 * scrim tap or back press (return false), for example to ask before discarding changes.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskeniSheet(
    onDismissRequest: () -> Unit,
    title: String?,
    modifier: Modifier = Modifier,
    supportingText: String? = null,
    headerAction: (@Composable () -> Unit)? = null,
    actions: (@Composable RowScope.() -> Unit)? = null,
    skipPartiallyExpanded: Boolean = true,
    fillHeight: Boolean = false,
    confirmDismiss: () -> Boolean = { true },
    content: @Composable ColumnScope.() -> Unit,
) {
    val canDismiss by rememberUpdatedState(confirmDismiss)
    if (modalsAsDialogs()) {
        Dialog(onDismissRequest = { if (canDismiss()) onDismissRequest() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            ModalSurface(modifier) {
                ModalBody(title, supportingText, headerAction, actions, inDialog = true, content = content)
            }
        }
    } else {
        val state = rememberModalBottomSheetState(
            skipPartiallyExpanded = skipPartiallyExpanded,
            confirmValueChange = { it != SheetValue.Hidden || canDismiss() },
        )
        ModalBottomSheet(
            onDismissRequest = onDismissRequest,
            sheetState = state,
            shape = ModalTokens.sheetShape,
            containerColor = modalContainer,
            tonalElevation = 0.dp,
            modifier = modifier,
        ) {
            ModalBody(
                title, supportingText, headerAction, actions, inDialog = false,
                modifier = if (fillHeight) Modifier.fillMaxHeight() else Modifier,
                content = content,
            )
        }
    }
}

/** The centred container of a sheet shown as a dialog on wide windows. */
@Composable
fun ModalSurface(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val window = LocalWindowInfo.current.containerSize
    val maxHeight: Dp = with(LocalDensity.current) { (window.height * ModalTokens.wideMaxHeightFraction).toDp() }
    Surface(
        modifier = modifier
            .width(modalWidth(ModalTokens.wideMinWidth, ModalTokens.wideMaxWidth, margin = ModalTokens.padding))
            .then(if (maxHeight > 0.dp) Modifier.heightIn(max = maxHeight) else Modifier),
        shape = ModalTokens.dialogShape,
        color = modalContainer,
        tonalElevation = 0.dp,
        shadowElevation = 6.dp,
        content = content,
    )
}

/**
 * A modal's width: the window's width less [margin] on each side, kept between [min] and [max] (and
 * never wider than the window). The dialog window wraps exactly this, so a tap beside it dismisses.
 */
@Composable
private fun modalWidth(min: Dp, max: Dp, margin: Dp): Dp {
    val window = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.width.toDp() }
    if (window <= 0.dp) return max
    return (window - margin * 2).coerceIn(min, max).coerceAtMost(window)
}

@Composable
private fun ModalBody(
    title: String?,
    supportingText: String?,
    headerAction: (@Composable () -> Unit)?,
    actions: (@Composable RowScope.() -> Unit)?,
    inDialog: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    if (title == null && actions == null) {
        // Bare: the content brings its own header and actions (quick add).
        Column(modifier.fillMaxWidth()) { content() }
        return
    }
    Column(modifier.fillMaxWidth()) {
        if (title != null) {
            Row(
                Modifier.fillMaxWidth().padding(
                    start = ModalTokens.padding,
                    end = if (headerAction != null) 12.dp else ModalTokens.padding,
                    top = if (inDialog) ModalTokens.padding else 0.dp,
                    bottom = ModalTokens.titleGap,
                ),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    ModalTitle(title)
                    supportingText?.let { ModalSupportingText(it) }
                }
                headerAction?.invoke()
            }
        } else if (inDialog) {
            Spacer(Modifier.height(12.dp))
        }
        Column(Modifier.weight(1f, fill = false).fillMaxWidth()) { content() }
        if (actions != null) {
            Row(
                Modifier.fillMaxWidth().padding(
                    start = ModalTokens.padding, end = ModalTokens.padding,
                    top = if (inDialog) ModalTokens.actionsGap else 16.dp,
                    bottom = if (inDialog) ModalTokens.padding else 16.dp,
                ),
                horizontalArrangement = Arrangement.spacedBy(ModalTokens.buttonGap, Alignment.End),
                verticalAlignment = Alignment.CenterVertically,
                content = actions,
            )
        } else {
            Spacer(Modifier.height(if (inDialog) ModalTokens.padding else 16.dp))
        }
    }
}

// ---- Date and time pickers ----

/**
 * Material's date picker in a dialog: [title] over the calendar, then [extra] (such as Clear),
 * Cancel and [confirm] at the bottom end.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskeniDatePickerDialog(
    title: String,
    state: DatePickerState,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
    confirm: String = "Save",
    extra: Pair<String, () -> Unit>? = null,
    dismiss: String = "Cancel",
    onCancel: () -> Unit = onDismiss,
) {
    val colors = DatePickerDefaults.colors(containerColor = modalContainer)
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = { ModalButton(confirm, onClick = onConfirm, enabled = state.selectedDateMillis != null) },
        dismissButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(ModalTokens.buttonGap)) {
                extra?.let { (label, run) -> ModalButton(label, onClick = run) }
                ModalButton(dismiss, onClick = onCancel)
            }
        },
        shape = ModalTokens.dialogShape,
        tonalElevation = 0.dp,
        colors = colors,
    ) {
        DatePicker(
            state = state,
            colors = colors,
            title = { Text(title, style = MaterialTheme.typography.labelLarge, maxLines = 2, modifier = Modifier.padding(start = 24.dp, end = 12.dp, top = 16.dp)) },
        )
    }
}

/** Material's time picker in a dialog, with the same buttons as [TaskeniDatePickerDialog]. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskeniTimePickerDialog(
    title: String,
    state: TimePickerState,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
    confirm: String = "Save",
    confirmEnabled: Boolean = true,
    extra: Pair<String, () -> Unit>? = null,
    dismiss: String = "Cancel",
    onCancel: () -> Unit = onDismiss,
    footer: (@Composable () -> Unit)? = null,
) {
    TimePickerDialog(
        onDismissRequest = onDismiss,
        title = { Text(title, style = MaterialTheme.typography.labelLarge) },
        confirmButton = { ModalButton(confirm, onClick = onConfirm, enabled = confirmEnabled) },
        dismissButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(ModalTokens.buttonGap)) {
                extra?.let { (label, run) -> ModalButton(label, onClick = run) }
                ModalButton(dismiss, onClick = onCancel)
            }
        },
        shape = ModalTokens.dialogShape,
        containerColor = modalContainer,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            TimePicker(state = state, colors = TimePickerDefaults.colors(containerColor = modalContainer))
            footer?.invoke()
        }
    }
}

/**
 * Pick a moment: a date (none in the past), then a time that must be in the future ("Remind me").
 * [initialMillis] seeds both steps; [hint] explains what happens then, under the clock.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DateThenTimeDialog(
    title: String,
    initialMillis: Long,
    onPick: (Long) -> Unit,
    onDismiss: () -> Unit,
    dateTitle: String = title,
    hint: String? = null,
    confirm: String = "Set reminder",
) {
    val zone = remember { ZoneId.systemDefault() }
    val start = remember(initialMillis) { Instant.ofEpochMilli(initialMillis).atZone(zone) }
    val today = remember { LocalDate.now(zone) }
    var day by rememberSaveable { mutableStateOf<Long?>(null) }
    if (day == null) {
        val dateState = rememberDatePickerState(
            initialSelectedDateMillis = start.toLocalDate().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                    !Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isBefore(today)
                override fun isSelectableYear(year: Int): Boolean = year >= today.year
            },
        )
        TaskeniDatePickerDialog(dateTitle, dateState, onDismiss = onDismiss, onConfirm = { day = dateState.selectedDateMillis }, confirm = "Next")
    } else {
        val is24 = android.text.format.DateFormat.is24HourFormat(LocalContext.current)
        val timeState = rememberTimePickerState(start.hour, start.minute, is24)
        val date = Instant.ofEpochMilli(day!!).atZone(ZoneOffset.UTC).toLocalDate()
        val at = date.atTime(timeState.hour, timeState.minute).atZone(zone).toInstant().toEpochMilli()
        val future = at > System.currentTimeMillis()
        TaskeniTimePickerDialog(
            title = title,
            state = timeState,
            onDismiss = onDismiss,
            onConfirm = { onPick(at); onDismiss() },
            confirm = confirm,
            confirmEnabled = future,
            dismiss = "Back",
            onCancel = { day = null },
            footer = {
                val text = if (future) hint else "Pick a time in the future."
                if (text != null) {
                    ModalSupportingText(text, color = if (future) TaskeniTheme.colors.secondary else TaskeniTheme.colors.danger)
                }
            },
        )
    }
}
