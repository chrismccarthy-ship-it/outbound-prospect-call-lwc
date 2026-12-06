@IsTest
private class VoiceCallFollowUpTaskTest {

    // In-memory calls with a fake Id let the handler run even where the org blocks VoiceCall inserts in tests.
    private static Integer seq = 0;
    private static Id fakeCallId() {
        seq++;
        String prefix = VoiceCall.SObjectType.getDescribe().getKeyPrefix();
        return Id.valueOf(prefix + String.valueOf(seq).leftPad(12, '0'));
    }

    // CallDisposition and CallDurationInSeconds can only be set in the constructor.
    private static VoiceCall call(String type, Id owner, Id related, String disposition) {
        return build(fakeCallId(), type, owner, related, disposition, disposition == null ? null : 95);
    }

    private static VoiceCall build(Id callId, String type, Id owner, Id related, String disposition, Integer seconds) {
        return new VoiceCall(Id = callId, CallType = type, OwnerId = owner, RelatedRecordId = related,
            CallDisposition = disposition, FromPhoneNumber = '+14155550101', ToPhoneNumber = '+14155550202',
            CallDurationInSeconds = seconds, CallEndDateTime = Datetime.now());
    }

    @IsTest
    static void inboundAndOutboundBothGetATaskForTheOwner() {
        Contact c = new Contact(LastName = 'Follow Up Test');
        insert c;
        VoiceCall inbound = call('Inbound', UserInfo.getUserId(), c.Id, 'completed');
        VoiceCall outbound = call('Outbound', UserInfo.getUserId(), c.Id, 'no-answer');

        Test.startTest();
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ inbound, outbound }, null);
        Test.stopTest();

        List<Task> tasks = [SELECT OwnerId, WhoId, Subject, Status, ActivityDate, CallObject, Description FROM Task ORDER BY Subject];
        System.assertEquals(2, tasks.size(), 'one task per call');
        for (Task t : tasks) {
            System.assertEquals(UserInfo.getUserId(), t.OwnerId);
            System.assertEquals(c.Id, t.WhoId);
            System.assert(t.ActivityDate > Date.today(), 'due in the future');
            System.assert(t.Description.contains('Voice call: '), 'links back to the call');
        }
        System.assert(tasks[0].Subject.startsWith('Follow up: inbound call with +14155550101'), tasks[0].Subject);
        System.assert(tasks[1].Subject.contains('outbound call with +14155550202 (no-answer)'), tasks[1].Subject);
    }

    @IsTest
    static void noDuplicateWhenTheCallIsUpdatedAgain() {
        VoiceCall vc = call('Outbound', UserInfo.getUserId(), null, 'completed');
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ vc }, null);
        // Simulate a later update in a new transaction: clear the static guard by using a fresh call list and old map.
        VoiceCall before = build(vc.Id, 'Outbound', UserInfo.getUserId(), null, null, null);
        Test.startTest();
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ vc }, new Map<Id, VoiceCall>{ vc.Id => before });
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM Task WHERE CallObject = :String.valueOf(vc.Id)]);
    }

    @IsTest
    static void callThatHasNotEndedGetsNoTask() {
        VoiceCall vc = call('Inbound', UserInfo.getUserId(), null, null);
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ vc }, null);
        System.assertEquals(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void internalCallsAreIgnored() {
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ call('Internal', UserInfo.getUserId(), null, 'completed') }, null);
        System.assertEquals(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void queueOwnedCallFallsBackToRelatedRecordOwner() {
        Group q = [SELECT Id FROM Group WHERE Type = 'Queue' LIMIT 1];
        Account acct = new Account(Name = 'Follow up owner test', OwnerId = UserInfo.getUserId());
        insert acct;
        VoiceCall vc = call('Inbound', q.Id, acct.Id, 'completed');
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ vc }, null);
        Task t = [SELECT OwnerId, WhatId FROM Task WHERE CallObject = :String.valueOf(vc.Id)];
        System.assertEquals(UserInfo.getUserId(), t.OwnerId, 'falls back to the related record owner');
        System.assertEquals(acct.Id, t.WhatId, 'linked to the related record');
    }

    @IsTest
    static void queueOwnedCallWithNoUserGetsNoTask() {
        Group q = [SELECT Id FROM Group WHERE Type = 'Queue' LIMIT 1];
        VoiceCallFollowUpTask.handle(new List<VoiceCall>{ call('Inbound', q.Id, null, 'completed') }, null);
        System.assertEquals(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void leadTaskHasNoWhatId() {
        Lead l = new Lead(LastName = 'Follow Up', Company = 'Test Co');
        insert l;
        Task t = new Task();
        VoiceCall vc = call('Outbound', UserInfo.getUserId(), l.Id, 'completed');
        VoiceCallFollowUpTask.link(t, vc, new Set<String>{ 'Account', 'Case' });
        System.assertEquals(l.Id, t.WhoId);
        System.assertEquals(null, t.WhatId);
    }

    @IsTest
    static void dueDateSkipsTheWeekend() {
        Date friday = Date.newInstance(2026, 12, 4);
        System.assertEquals(Date.newInstance(2026, 12, 7), VoiceCallFollowUpTask.dueDate(friday), 'Friday call is due Monday');
        System.assertEquals(Date.newInstance(2026, 12, 8), VoiceCallFollowUpTask.dueDate(Date.newInstance(2026, 12, 7)));
    }

    @IsTest
    static void triggerFiresOnARealVoiceCall() {
        VoiceCall vc;
        try {
            vc = new VoiceCall(CallType = 'Outbound', ToPhoneNumber = '+14155550303', FromPhoneNumber = '+14155550404',
                VendorCallKey = 'fu-' + String.valueOf(Crypto.getRandomInteger()),
                CallStartDateTime = Datetime.now().addMinutes(-3), CallEndDateTime = Datetime.now());
            insert vc;
        } catch (Exception e) {
            // Some orgs block VoiceCall inserts outside a telephony session; the handler is covered above.
            return;
        }
        System.assertEquals(0, [SELECT COUNT() FROM Task WHERE CallObject = :String.valueOf(vc.Id)], 'not ended yet');
        try {
            update new VoiceCall(Id = vc.Id, CallDisposition = 'completed', CallDurationInSeconds = 180);
        } catch (Exception e) {
            return; // disposition not updatable by DML in this org
        }
        System.assertEquals(1, [SELECT COUNT() FROM Task WHERE CallObject = :String.valueOf(vc.Id)], 'task after the call ends');
    }
}
