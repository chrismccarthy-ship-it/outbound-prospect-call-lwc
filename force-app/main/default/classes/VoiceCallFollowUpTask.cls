/**
 * Creates one open follow-up Task when a voice call ends, for inbound and outbound calls alike,
 * and assigns it to whoever owned the call.
 *
 * When is a call "ended"? When CallDisposition is set (completed, missed, no answer, and so on)
 * or CallDurationInSeconds or CallEndDateTime is filled in. Disposition and duration are written
 * by the telephony system and can't be set from Apex, so the end time also counts. The Task stores the VoiceCall Id in the standard
 * Task.CallObject field, so a call never gets a second Task even though other automation updates
 * VoiceCall again after the call.
 *
 * Who gets the Task (first one that is an active user):
 *   1. VoiceCall owner
 *   2. VoiceCall.UserId (the agent on the call)
 *   3. The Omni-Channel agent who accepted the call (AgentWork), if the org uses Omni-Channel
 *   4. The owner of the related record (for example the Case)
 * Inbound calls can stay owned by a queue, and a Task cannot be owned by a queue, hence the fallbacks.
 * A call with no user found gets no Task.
 *
 * Runs without sharing: it must read the owners of related records and AgentWork whatever the running
 * user can see, because telephony integration users often update VoiceCall.
 */
public without sharing class VoiceCallFollowUpTask {

    public static final Set<String> CALL_TYPES = new Set<String>{ 'Inbound', 'Outbound', 'Callback', 'Transfer' };
    public static final Integer DUE_IN_DAYS = 1;

    private static Set<Id> handled = new Set<Id>();

    public static void handle(List<VoiceCall> calls, Map<Id, VoiceCall> oldMap) {
        List<VoiceCall> ended = new List<VoiceCall>();
        for (VoiceCall vc : calls) {
            if (vc.Id == null || handled.contains(vc.Id) || !CALL_TYPES.contains(vc.CallType)) {
                continue;
            }
            VoiceCall old = oldMap == null ? null : oldMap.get(vc.Id);
            if (isEnded(vc) && (old == null || !isEnded(old) || old.OwnerId != vc.OwnerId)) {
                ended.add(vc);
            }
        }
        if (ended.isEmpty()) {
            return;
        }

        Set<String> callIds = new Set<String>();
        for (VoiceCall vc : ended) {
            callIds.add(String.valueOf(vc.Id));
        }
        Set<String> already = new Set<String>();
        for (Task t : [SELECT CallObject FROM Task WHERE CallObject IN :callIds]) {
            already.add(t.CallObject);
        }

        Map<Id, Id> agentByCall = agentsFromOmni(ended);
        Map<Id, Id> ownerByRecord = relatedOwners(ended);
        Set<Id> candidateUsers = new Set<Id>();
        for (VoiceCall vc : ended) {
            candidateUsers.addAll(new List<Id>{ vc.OwnerId, vc.UserId, agentByCall.get(vc.Id), ownerByRecord.get(vc.RelatedRecordId) });
        }
        candidateUsers.remove(null);
        Set<Id> activeUsers = new Map<Id, User>([SELECT Id FROM User WHERE Id IN :candidateUsers AND IsActive = true]).keySet();

        Set<String> whatTypes = new Set<String>();
        for (Schema.SObjectType t : Task.WhatId.getDescribe().getReferenceTo()) {
            whatTypes.add(t.getDescribe().getName());
        }
        String status = defaultValue(Task.Status.getDescribe(), 'Not Started');
        String priority = defaultValue(Task.Priority.getDescribe(), 'Normal');

        List<Task> tasks = new List<Task>();
        for (VoiceCall vc : ended) {
            handled.add(vc.Id);
            if (already.contains(String.valueOf(vc.Id))) {
                continue;
            }
            Id owner = pickOwner(new List<Id>{ vc.OwnerId, vc.UserId, agentByCall.get(vc.Id), ownerByRecord.get(vc.RelatedRecordId) }, activeUsers);
            if (owner == null) {
                continue;
            }
            Task t = new Task(
                OwnerId = owner,
                Subject = subject(vc),
                Status = status,
                Priority = priority,
                ActivityDate = dueDate(Date.today()),
                CallObject = String.valueOf(vc.Id),
                Description = description(vc)
            );
            link(t, vc, whatTypes);
            tasks.add(t);
        }
        if (!tasks.isEmpty()) {
            // Partial success: one bad call must not roll back the telephony update that fired this.
            Database.insert(tasks, false);
        }
    }

    @TestVisible
    private static Boolean isEnded(VoiceCall vc) {
        return !String.isBlank(vc.CallDisposition) || vc.CallDurationInSeconds != null || vc.CallEndDateTime != null;
    }

    @TestVisible
    private static Id pickOwner(List<Id> candidates, Set<Id> activeUsers) {
        for (Id c : candidates) {
            if (c != null && c.getSObjectType() == User.SObjectType && activeUsers.contains(c)) {
                return c;
            }
        }
        return null;
    }

    @TestVisible
    private static Date dueDate(Date fromDay) {
        Date d = fromDay.addDays(DUE_IN_DAYS);
        String day = Datetime.newInstance(d, Time.newInstance(12, 0, 0, 0)).format('EEE');
        if (day == 'Sat') {
            d = d.addDays(2);
        } else if (day == 'Sun') {
            d = d.addDays(1);
        }
        return d;
    }

    @TestVisible
    private static String subject(VoiceCall vc) {
        String s = 'Follow up: ' + vc.CallType.toLowerCase() + ' call';
        String other = otherParty(vc);
        if (!String.isBlank(other)) {
            s += ' with ' + other;
        }
        if (!String.isBlank(vc.CallDisposition) && vc.CallDisposition.toLowerCase() != 'completed') {
            s += ' (' + vc.CallDisposition + ')';
        }
        return s.abbreviate(255);
    }

    private static String otherParty(VoiceCall vc) {
        return vc.CallType == 'Inbound' ? vc.FromPhoneNumber : vc.ToPhoneNumber;
    }

    @TestVisible
    private static String description(VoiceCall vc) {
        List<String> lines = new List<String>{
            'Created automatically when the call ended.',
            'Call type: ' + vc.CallType,
            'Other party: ' + (String.isBlank(otherParty(vc)) ? 'unknown' : otherParty(vc)),
            'Outcome: ' + (String.isBlank(vc.CallDisposition) ? 'not recorded' : vc.CallDisposition)
        };
        if (vc.CallDurationInSeconds != null) {
            lines.add('Duration: ' + (vc.CallDurationInSeconds / 60) + ' min ' + Math.mod(vc.CallDurationInSeconds, 60) + ' s');
        }
        if (vc.CallEndDateTime != null) {
            lines.add('Ended: ' + vc.CallEndDateTime.format());
        }
        String plan = callPlan(vc);
        if (!String.isBlank(plan)) {
            lines.add('');
            lines.add('Call plan from before the call:');
            lines.add(plan.abbreviate(2000));
        }
        lines.add('');
        lines.add('Voice call: ' + Url.getOrgDomainUrl().toExternalForm() + '/' + vc.Id);
        return String.join(lines, '\n').abbreviate(32000);
    }

    // Call_Plan__c is part of this package; read it defensively so the class still works if the field is removed.
    private static String callPlan(VoiceCall vc) {
        try {
            Object v = vc.get('Call_Plan__c');
            return v == null ? null : String.valueOf(v);
        } catch (Exception e) {
            return null;
        }
    }

    /** Contact or Lead goes on WhoId; any activity-enabled record goes on WhatId. A Lead Task cannot have a WhatId. */
    @TestVisible
    private static void link(Task t, VoiceCall vc, Set<String> whatTypes) {
        List<Id> candidates = new List<Id>{ vc.RelatedRecordId };
        for (String f : new List<String>{ 'Contact__c', 'Case__c' }) {
            try {
                Object v = vc.get(f);
                if (v != null) {
                    candidates.add((Id) v);
                }
            } catch (Exception e) {
                // field not in this org
            }
        }
        for (Id rid : candidates) {
            if (rid == null) {
                continue;
            }
            Schema.SObjectType type = rid.getSObjectType();
            if ((type == Contact.SObjectType || type == Lead.SObjectType) && t.WhoId == null) {
                t.WhoId = rid;
            } else if (t.WhatId == null && whatTypes.contains(type.getDescribe().getName())) {
                t.WhatId = rid;
            }
        }
        if (t.WhoId != null && t.WhoId.getSObjectType() == Lead.SObjectType) {
            t.WhatId = null;
        }
    }

    /** Latest accepted Omni-Channel work per call. Dynamic so the class compiles in orgs without Omni-Channel. */
    private static Map<Id, Id> agentsFromOmni(List<VoiceCall> calls) {
        Map<Id, Id> out = new Map<Id, Id>();
        if (Schema.getGlobalDescribe().get('AgentWork') == null) {
            return out;
        }
        Set<Id> ids = new Map<Id, VoiceCall>(calls).keySet();
        try {
            for (SObject w : Database.query(
                    'SELECT WorkItemId, UserId FROM AgentWork WHERE WorkItemId IN :ids AND AcceptDateTime != null ORDER BY AcceptDateTime ASC')) {
                out.put((Id) w.get('WorkItemId'), (Id) w.get('UserId'));
            }
        } catch (Exception e) {
            // No access or field differences: fall through to the next owner option.
        }
        return out;
    }

    /** Owner of each related record, for records whose object has an OwnerId. */
    private static Map<Id, Id> relatedOwners(List<VoiceCall> calls) {
        Map<Schema.SObjectType, Set<Id>> byType = new Map<Schema.SObjectType, Set<Id>>();
        for (VoiceCall vc : calls) {
            if (vc.RelatedRecordId != null) {
                Schema.SObjectType t = vc.RelatedRecordId.getSObjectType();
                if (!byType.containsKey(t)) {
                    byType.put(t, new Set<Id>());
                }
                byType.get(t).add(vc.RelatedRecordId);
            }
        }
        Map<Id, Id> out = new Map<Id, Id>();
        for (Schema.SObjectType t : byType.keySet()) {
            if (!t.getDescribe().fields.getMap().containsKey('ownerid')) {
                continue;
            }
            Set<Id> ids = byType.get(t);
            try {
                for (SObject r : Database.query('SELECT Id, OwnerId FROM ' + t.getDescribe().getName() + ' WHERE Id IN :ids')) {
                    out.put(r.Id, (Id) r.get('OwnerId'));
                }
            } catch (Exception e) {
                // Skip objects that cannot be queried.
            }
        }
        return out;
    }

    private static String defaultValue(Schema.DescribeFieldResult f, String fallback) {
        for (Schema.PicklistEntry e : f.getPicklistValues()) {
            if (e.isDefaultValue() && e.isActive()) {
                return e.getValue();
            }
        }
        return fallback;
    }
}
