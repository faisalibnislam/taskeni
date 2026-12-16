package app.taskeni.android.domain

// The pure parts of apple/TaskeniKit/Sources/TaskeniKit/QuickAdd/QuickAddService.swift: building
// the POST /tasks body for a quick-add line and deciding on the strict-mode retry. The network
// layer does the calls:
//
//   val first = QuickAddService.draft(line, boardId, today, clientKey = key)
//   QuickAddService.validate(first.body)?.let { error(it) }
//   try { create(first.body); note = QuickAddService.successNote(first.parsed) }
//   catch (e: HttpError) {
//       if (!QuickAddService.shouldRetryStrict(e.status, e.message)) throw e
//       create(QuickAddService.draft(line, boardId, today, strict = true, clientKey = key).body)
//       note = QuickAddService.strictRetryNote(e.message)
//   }

data class QuickAddDraft(val body: NewTask, val parsed: QuickAddResult)

object QuickAddService {
    const val EMPTY_TITLE_MESSAGE = "Give the task a title."
    const val REPEAT_NOTE = "Quick add can't set repeat rules. Open the task in Taskeni to set the repeat."

    /**
     * The POST body for [line]. [strict] leaves @people / #labels in the title (used after the
     * server rejected one of them). [dueDate] and [priority] override what the line says.
     */
    fun draft(
        line: String,
        boardId: String,
        today: String,
        strict: Boolean = false,
        description: String? = null,
        dueDate: String? = null,
        priority: QuickAddPriority? = null,
        clientKey: String? = null,
    ): QuickAddDraft {
        val ctx = if (strict) QuickAddContext(today, members = emptyList(), labels = emptyList()) else QuickAddContext(today)
        var parsed = QuickAdd.parse(line, ctx)
        if (dueDate != null) parsed = parsed.copy(dueDate = dueDate)
        if (priority != null) parsed = parsed.copy(priority = priority)
        val body = NewTask.fromParsed(parsed, board = boardId, description = description).copy(clientKey = clientKey)
        return QuickAddDraft(body, parsed)
    }

    /** The error to show instead of sending, or null when the body can be sent. */
    fun validate(body: NewTask): String? = if (body.title.isEmpty()) EMPTY_TITLE_MESSAGE else null

    /**
     * True for 400s that mean a person or label in the quick-add text didn't resolve (Swift's
     * `APIError.isUnresolvedReference`; the API answers 400, 409 and 422 with a bad-request message).
     */
    fun isUnresolvedReference(message: String): Boolean =
        message.contains("has no label") || message.contains("No one called") ||
            message.contains("matches more than one person") || message.contains("can't see the")

    /** Whether a failed first attempt should be resent once as [draft] with `strict = true`. */
    fun shouldRetryStrict(status: Int, message: String): Boolean =
        status in BAD_REQUEST_STATUSES && isUnresolvedReference(message)

    /** The note shown after a first-attempt success. */
    fun successNote(parsed: QuickAddResult): String? = if (parsed.repeat != null) REPEAT_NOTE else null

    /** The note shown after the strict retry succeeded; [serverMessage] is the first attempt's error. */
    fun strictRetryNote(serverMessage: String): String =
        "${serverMessage.ifEmpty { "Taskeni couldn't accept that request." }} Left it in the title."

    private val BAD_REQUEST_STATUSES = setOf(400, 409, 422)
}
