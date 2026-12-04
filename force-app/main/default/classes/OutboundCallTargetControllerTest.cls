@IsTest
private class OutboundCallTargetControllerTest {

    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Acme Test', Phone = '(415) 555-0100');
        insert a;
        Contact c = new Contact(LastName = 'Rivera', AccountId = a.Id, Phone = '415-555-0111', MobilePhone = '4155550122');
        insert c;
        Contact noPhone = new Contact(LastName = 'Nophone', AccountId = a.Id);
        insert noPhone;
    }

    private static OutboundCallTargetController.Target run(String recordId, String mode, String lookup, String target, String phone, String name, String pf) {
        return OutboundCallTargetController.resolve(recordId, mode, lookup, target, phone, name, pf);
    }

    // Some orgs (SDOs) ship Case flows that fail inside tests. Skip the Case assertions there instead of failing the class.
    private static Boolean tryInsert(List<SObject> rows) {
        try {
            insert rows;
            return true;
        } catch (DmlException e) {
            return false;
        }
    }

    @IsTest
    static void thisRecordAccountAndContact() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Rivera'];
        OutboundCallTargetController.Target ta = run(a.Id, 'This record', null, null, null, null, null);
        System.assertEquals('+14155550100', ta.phone);
        System.assertEquals('(415) 555-0100', ta.displayPhone);
        System.assertEquals('Acme Test', ta.name);
        OutboundCallTargetController.Target tc = run(c.Id, null, null, null, null, null, null);
        System.assertEquals('+14155550111', tc.phone);
        OutboundCallTargetController.Target tm = run(c.Id, 'This record', null, null, null, null, 'MobilePhone');
        System.assertEquals('+14155550122', tm.phone, 'A named phone field wins');
    }

    @IsTest
    static void caseUsesContactThenAccount() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Rivera'];
        Contact noPhone = [SELECT Id FROM Contact WHERE LastName = 'Nophone'];
        Case withContact = new Case(Subject = 'a', ContactId = c.Id, AccountId = a.Id);
        Case fallBack = new Case(Subject = 'b', ContactId = noPhone.Id, AccountId = a.Id);
        Case empty = new Case(Subject = 'c');
        if (!tryInsert(new List<Case>{ withContact, fallBack, empty })) {
            return;
        }
        System.assertEquals('+14155550111', run(withContact.Id, 'This record', null, null, null, null, null).phone);
        System.assertEquals('+14155550100', run(fallBack.Id, 'This record', null, null, null, null, null).phone);
        System.assertNotEquals(null, run(empty.Id, 'This record', null, null, null, null, null).message);
    }

    @IsTest
    static void opportunityUsesPrimaryContactRoleThenAccount() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Rivera'];
        Opportunity withRole = new Opportunity(Name = 'o1', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        Opportunity noRole = new Opportunity(Name = 'o2', AccountId = a.Id, StageName = 'Prospecting', CloseDate = Date.today().addDays(30));
        insert new List<Opportunity>{ withRole, noRole };
        insert new OpportunityContactRole(OpportunityId = withRole.Id, ContactId = c.Id, IsPrimary = true);
        System.assertEquals('+14155550111', run(withRole.Id, 'This record', null, null, null, null, null).phone);
        System.assertEquals('+14155550100', run(noRole.Id, 'This record', null, null, null, null, null).phone);
    }

    @IsTest
    static void lookupField() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Rivera'];
        Case cs = new Case(Subject = 'x', ContactId = c.Id, AccountId = a.Id);
        Case noAcct = new Case(Subject = 'y');
        if (!tryInsert(new List<Case>{ cs, noAcct })) {
            return;
        }
        System.assertEquals('+14155550100', run(cs.Id, 'Lookup field', 'AccountId', null, null, null, null).phone);
        System.assertEquals('+14155550111', run(cs.Id, 'Lookup field', 'contactid', null, null, null, null).phone);
        System.assert(run(noAcct.Id, 'Lookup field', 'AccountId', null, null, null, null).message.contains('empty'));
        System.assert(run(cs.Id, 'Lookup field', 'Subject', null, null, null, null).message.contains('not a lookup'));
        System.assert(run(cs.Id, 'Lookup field', 'Nope__c', null, null, null, null).message.contains('no field'));
        System.assert(run(cs.Id, 'Lookup field', null, null, null, null, null).message.contains('API name'));
    }

    @IsTest
    static void hardcodedRecordAndPhone() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        Contact noPhone = [SELECT Id FROM Contact WHERE LastName = 'Nophone'];
        System.assertEquals('+14155550100', run(null, 'Specific record', null, a.Id, null, null, null).phone);
        System.assert(run(null, 'Specific record', null, noPhone.Id, null, null, null).message.contains('no phone'));
        System.assert(run(null, 'Specific record', null, 'bogus', null, null, null).message.contains('not a valid'));
        System.assert(run(null, 'Specific record', null, UserInfo.getUserId(), null, null, null).message.contains('Only Account'));
        OutboundCallTargetController.Target tp = run(null, 'Specific phone number', null, null, '+44 20 7946 0958', 'London desk', null);
        System.assertEquals('+442079460958', tp.phone);
        System.assertEquals('London desk', tp.name);
        System.assertNotEquals(null, run(null, 'Specific phone number', null, null, '  ', null, null).message);
    }

    @IsTest
    static void guardRails() {
        System.assert(run(null, 'This record', null, null, null, null, null).message.contains('No current record'));
        System.assert(run('001000000000000', 'Nonsense', null, null, null, null, null).message.contains('Unknown'));
        Task t = new Task(Subject = 'T');
        insert t;
        System.assert(run(t.Id, 'This record', null, null, null, null, null).message.contains('no phone of its own'));
    }

    @IsTest
    static void normalizeAndFormat() {
        System.assertEquals('+14155550100', OutboundCallTargetController.normalize('415.555.0100'));
        System.assertEquals('+14155550100', OutboundCallTargetController.normalize('1 (415) 555-0100'));
        System.assertEquals('+14155550100', OutboundCallTargetController.normalize('415-555-0100 ext. 22'));
        System.assertEquals('+14155550100', OutboundCallTargetController.normalize('415-555-0100 x9'));
        System.assertEquals('+442079460958', OutboundCallTargetController.normalize('+44 (20) 7946-0958'));
        System.assertEquals('5551', OutboundCallTargetController.normalize('5551'));
        System.assertEquals(null, OutboundCallTargetController.normalize('n/a'));
        System.assertEquals(null, OutboundCallTargetController.normalize(null));
        System.assertEquals('(415) 555-0100', OutboundCallTargetController.format('+14155550100'));
        System.assertEquals('+442079460958', OutboundCallTargetController.format('+442079460958'));
    }
}
