import 'package:whisper/helper/privacy_log.dart';

/// What was being done in a conversation when it failed.
enum ConversationOperationKind {
  deleteFile,
  sendDroppedFiles,
  readClipboard,
  sendClipboardFiles,
  sendClipboardImage,
  pickFiles,
  sendText,
  openLink,
}

void logConversationFailure(ConversationOperationKind kind, Object error) {
  privacyLog.event(PrivacyEvent.localOperation, <PrivacyField, Object>{
    PrivacyField.kind: kind,
    PrivacyField.success: false,
    PrivacyField.errorType: privacyLog.errorType(error),
  });
}
