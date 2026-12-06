trigger VoiceCallFollowUpTaskTrigger on VoiceCall (after insert, after update) {
    VoiceCallFollowUpTask.handle(Trigger.new, Trigger.oldMap);
}
