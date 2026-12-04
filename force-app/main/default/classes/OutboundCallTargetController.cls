/**
 * Resolves WHO the Outbound Call Button should dial.
 *
 * Modes (match the Lightning App Builder "Call target" picklist):
 *   This record            Account / Contact / Lead use their own phone. Case uses Contact then Account.
 *                          Opportunity uses the primary Contact Role then Account.
 *   Lookup field           Follow a lookup field (API name) on the current record to an Account, Contact or Lead.
 *   Specific record        A hardcoded Account / Contact / Lead Id, phone read from the record.
 *   Specific phone number  A hardcoded number, no record lookup.
 *
 * Runs with sharing and in user mode, so a rep only dials what they can read.
 * Returns a message instead of throwing so the component can show it inline.
 */
public with sharing class OutboundCallTargetController {

    public static final String MODE_THIS = 'This record';
    public static final String MODE_LOOKUP = 'Lookup field';
    public static final String MODE_RECORD = 'Specific record';
    public static final String MODE_PHONE = 'Specific phone number';

    // Phone-bearing standard fields per supported target object, in priority order.
    private static final Map<String, List<String>> STANDARD_PHONE_FIELDS = new Map<String, List<String>>{
        'Account' => new List<String>{ 'Phone', 'PersonMobilePhone' },
        'Contact' => new List<String>{ 'Phone', 'MobilePhone' },
        'Lead' => new List<String>{ 'Phone', 'MobilePhone' }
    };

    public class CallTargetException extends Exception {}

    public class Target {
        @AuraEnabled public String phone;          // normalized, what gets dialed
        @AuraEnabled public String displayPhone;   // friendly format for the UI
        @AuraEnabled public String name;
        @AuraEnabled public String targetId;
        @AuraEnabled public String targetObject;
        @AuraEnabled public String message;        // set when no number could be resolved
    }

    @AuraEnabled
    public static Target resolve(
        String recordId,
        String mode,
        String lookupField,
        String targetRecordId,
        String phoneNumber,
        String targetName,
        String phoneField
    ) {
        Target t = new Target();
        try {
            String m = String.isBlank(mode) ? MODE_THIS : mode.trim();
            if (m == MODE_PHONE) {
                t = fromPhone(phoneNumber, targetName);
            } else if (m == MODE_RECORD) {
                t = fromRecord(toId(targetRecordId, 'Specific record Id'), phoneField);
            } else if (m == MODE_LOOKUP) {
                t = fromLookup(toId(recordId, 'current record'), lookupField, phoneField);
            } else if (m == MODE_THIS) {
                t = fromThisRecord(toId(recordId, 'current record'), phoneField);
            } else {
                throw new CallTargetException('Unknown call target "' + m + '".');
            }
        } catch (Exception e) {
            t = new Target();
            t.message = e.getMessage();
        }
        return finish(t);
    }

    // ---- resolution strategies ----

    private static Target fromPhone(String phoneNumber, String targetName) {
        Target t = new Target();
        t.name = String.isBlank(targetName) ? null : targetName.trim();
        t.phone = normalize(phoneNumber);
        if (t.phone == null) {
            t.message = 'No phone number is configured on this button.';
        }
        return t;
    }

    private static Target fromLookup(Id current, String lookupField, String phoneField) {
        if (String.isBlank(lookupField)) {
            throw new CallTargetException('Enter the API name of the lookup field to follow, for example AccountId or ContactId.');
        }
        Schema.DescribeSObjectResult objDescribe = current.getSObjectType().getDescribe();
        Schema.SObjectField sf = objDescribe.fields.getMap().get(lookupField.trim().toLowerCase());
        if (sf == null) {
            throw new CallTargetException(objDescribe.getName() + ' has no field "' + lookupField.trim() + '".');
        }
        Schema.DescribeFieldResult fd = sf.getDescribe();
        Boolean pointsAtDialable = false;
        if (fd.getType() == Schema.DisplayType.REFERENCE) {
            for (Schema.SObjectType rt : fd.getReferenceTo()) {
                if (STANDARD_PHONE_FIELDS.containsKey(rt.getDescribe().getName())) {
                    pointsAtDialable = true;
                }
            }
        }
        if (!pointsAtDialable) {
            throw new CallTargetException(fd.getName() + ' is not a lookup to Account, Contact or Lead.');
        }
        String soql = 'SELECT ' + fd.getName() + ' FROM ' + objDescribe.getName() + ' WHERE Id = :current LIMIT 1';
        List<SObject> rows = Database.query(soql, AccessLevel.USER_MODE);
        Id target = rows.isEmpty() ? null : (Id) rows[0].get(fd.getName());
        if (target == null) {
            Target t = new Target();
            t.message = fd.getLabel() + ' is empty on this record.';
            return t;
        }
        return fromRecord(target, phoneField);
    }

    private static Target fromThisRecord(Id current, String phoneField) {
        String type = current.getSObjectType().getDescribe().getName();
        if (STANDARD_PHONE_FIELDS.containsKey(type)) {
            return fromRecord(current, phoneField);
        }
        List<Id> candidates = new List<Id>();
        if (type == 'Case') {
            for (Case c : [SELECT ContactId, AccountId FROM Case WHERE Id = :current WITH USER_MODE]) {
                candidates.add(c.ContactId);
                candidates.add(c.AccountId);
            }
        } else if (type == 'Opportunity') {
            for (Opportunity o : [
                SELECT AccountId,
                    (SELECT ContactId FROM OpportunityContactRoles ORDER BY IsPrimary DESC, CreatedDate ASC LIMIT 1)
                FROM Opportunity WHERE Id = :current WITH USER_MODE
            ]) {
                for (OpportunityContactRole r : o.OpportunityContactRoles) {
                    candidates.add(r.ContactId);
                }
                candidates.add(o.AccountId);
            }
        } else {
            throw new CallTargetException(type + ' has no phone of its own. Set Call target to "Lookup field" and name a lookup to an Account or Contact.');
        }
        Target firstMiss = null;
        for (Id candidate : candidates) {
            if (candidate == null) {
                continue;
            }
            Target t = fromRecord(candidate, phoneField);
            if (t.message == null) {
                return t;
            }
            if (firstMiss == null) {
                firstMiss = t;
            }
        }
        if (firstMiss != null) {
            return firstMiss;
        }
        Target none = new Target();
        none.message = 'This ' + type + ' has no Contact or Account to call.';
        return none;
    }

    private static Target fromRecord(Id target, String phoneField) {
        Schema.SObjectType st = target.getSObjectType();
        String typeName = st.getDescribe().getName();
        if (!STANDARD_PHONE_FIELDS.containsKey(typeName)) {
            throw new CallTargetException('Only Account, Contact or Lead records can be dialed, not ' + typeName + '.');
        }
        List<String> fields = phoneFields(st, typeName, phoneField);
        Target t = new Target();
        t.targetId = target;
        t.targetObject = typeName;
        if (fields.isEmpty()) {
            t.message = 'You do not have access to a phone field on ' + typeName + '.';
            return t;
        }
        String soql = 'SELECT Name, ' + String.join(fields, ', ') + ' FROM ' + typeName + ' WHERE Id = :target LIMIT 1';
        List<SObject> rows = Database.query(soql, AccessLevel.USER_MODE);
        if (rows.isEmpty()) {
            t.message = 'The ' + typeName + ' was not found or you do not have access to it.';
            return t;
        }
        t.name = (String) rows[0].get('Name');
        for (String f : fields) {
            String raw = (String) rows[0].get(f);
            String n = normalize(raw);
            if (n != null) {
                t.phone = n;
                return t;
            }
        }
        t.message = t.name + ' has no phone number (checked ' + String.join(fields, ', ') + ').';
        return t;
    }

    // ---- helpers ----

    private static List<String> phoneFields(Schema.SObjectType st, String typeName, String phoneField) {
        Map<String, Schema.SObjectField> fieldMap = st.getDescribe().fields.getMap();
        List<String> out = new List<String>();
        List<String> wanted = new List<String>();
        // A custom field named in App Builder wins, but only where it exists (Account vs Contact differ).
        if (String.isNotBlank(phoneField)) {
            wanted.add(phoneField.trim());
        }
        wanted.addAll(STANDARD_PHONE_FIELDS.get(typeName));
        for (String f : wanted) {
            Schema.SObjectField sf = fieldMap.get(f.toLowerCase());
            if (sf == null) {
                continue;
            }
            Schema.DescribeFieldResult fd = sf.getDescribe();
            Boolean textual = fd.getType() == Schema.DisplayType.PHONE || fd.getType() == Schema.DisplayType.STRING;
            if (fd.isAccessible() && textual && !out.contains(fd.getName())) {
                out.add(fd.getName());
            }
        }
        return out;
    }

    private static Id toId(String raw, String what) {
        if (String.isBlank(raw)) {
            throw new CallTargetException('No ' + what + ' is available. Place the button on a record page or hardcode a target.');
        }
        try {
            return Id.valueOf(raw.trim());
        } catch (Exception e) {
            throw new CallTargetException('"' + raw + '" is not a valid record Id.');
        }
    }

    private static Target finish(Target t) {
        if (t.phone != null) {
            t.displayPhone = format(t.phone);
        }
        return t;
    }

    /**
     * Strips punctuation and extensions. Ten digit numbers become +1, 11 digits starting with 1 become +1,
     * a leading + is kept. Anything else (internal extensions, short codes) is dialed as typed digits.
     */
    @TestVisible
    private static String normalize(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        String s = raw.trim().replaceAll('(?i)\\s*(x|ext\\.?|#)\\s*\\d+$', '');
        Boolean plus = s.startsWith('+');
        String digits = s.replaceAll('[^0-9]', '');
        if (String.isBlank(digits)) {
            return null;
        }
        if (plus) {
            return '+' + digits;
        }
        if (digits.length() == 10) {
            return '+1' + digits;
        }
        if (digits.length() == 11 && digits.startsWith('1')) {
            return '+' + digits;
        }
        return digits;
    }

    @TestVisible
    private static String format(String normalized) {
        if (normalized != null && normalized.length() == 12 && normalized.startsWith('+1')) {
            return '(' + normalized.substring(2, 5) + ') ' + normalized.substring(5, 8) + '-' + normalized.substring(8);
        }
        return normalized;
    }
}
