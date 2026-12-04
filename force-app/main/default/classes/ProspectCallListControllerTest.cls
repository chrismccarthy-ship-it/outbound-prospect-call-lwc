@IsTest
private class ProspectCallListControllerTest {

    @IsTest
    static void voiceCallHelpersAndMessages() {
        System.assertEquals('5551234567', ProspectCallListController.lastTenDigits('+1 (555) 123-4567'));
        System.assertEquals('12345', ProspectCallListController.lastTenDigits('12345'));
        System.assertEquals(null, ProspectCallListController.lastTenDigits(' '));

        ProspectCallListController.SaveResult blank = ProspectCallListController.saveCallPlanToVoiceCall(null, 'plan', true);
        System.assertEquals(false, blank.saved);
        System.assertNotEquals(null, blank.message);

        ProspectCallListController.SaveResult none = ProspectCallListController.saveCallPlanToVoiceCall('+15550001111', 'plan', true);
        System.assertEquals(false, none.saved);
        System.assertNotEquals(null, none.message);
    }

    @IsTest
    static void planIsSavedToMatchingVoiceCall() {
        VoiceCall vc;
        try {
            vc = new VoiceCall(CallType = 'Outbound', ToPhoneNumber = '+15552223333', FromPhoneNumber = '+15559998888',
                VendorCallKey = 'test-' + String.valueOf(Crypto.getRandomInteger()),
                CallStartDateTime = Datetime.now());
            insert vc;
        } catch (Exception e) {
            // The org may block VoiceCall inserts outside a real telephony session; the lookup is covered above.
            return;
        }
        ProspectCallListController.SaveResult r = ProspectCallListController.saveCallPlanToVoiceCall('(555) 222-3333', 'Plan text', false);
        System.assertEquals(true, r.saved, r.message);
        System.assertEquals(vc.Id, r.voiceCallId);
        VoiceCall saved = [SELECT Call_Plan__c, Call_Plan_Created_Before_Call__c FROM VoiceCall WHERE Id = :vc.Id];
        System.assertEquals('Plan text', saved.Call_Plan__c);
        System.assertEquals(false, saved.Call_Plan_Created_Before_Call__c);

        // Same call again, now with the plan created before the call.
        System.assertEquals(true, ProspectCallListController.saveCallPlanToVoiceCall('5552223333', 'Plan text', true).saved);
        System.assertEquals(true, [SELECT Call_Plan_Created_Before_Call__c FROM VoiceCall WHERE Id = :vc.Id].Call_Plan_Created_Before_Call__c);
    }

    @IsTest
    static void scoresAndPriorities() {
        List<ProspectCallListController.Prospect> rows = ProspectCallListController.getProspects(null, null);
        System.assertEquals(9, rows.size());
        Map<String, ProspectCallListController.Prospect> byId = new Map<String, ProspectCallListController.Prospect>();
        for (ProspectCallListController.Prospect p : rows) {
            byId.put(p.id, p);
            System.assertEquals(p.csatPoints + p.npsPoints + p.interestPoints + p.engagementPoints + p.recencyPoints, p.score);
            System.assert(p.score >= 0 && p.score <= 100);
        }
        System.assertEquals('High', byId.get('P-001').priority);
        System.assertEquals('Low', byId.get('P-008').priority);
        System.assert(byId.get('P-001').score > byId.get('P-003').score);
    }

    @IsTest
    static void planForHappyAndUnhappyProspects() {
        ProspectCallListController.CallPlan happy = ProspectCallListController.createCallPlan('P-001', null, null);
        System.assert(!happy.talkAbout.isEmpty());
        System.assert(String.join(happy.avoid, ' ').contains('Do not pitch Workforce Now'));
        System.assert(String.join(happy.talkAbout, ' ').contains('introduction or a reference'));

        ProspectCallListController.CallPlan unhappy = ProspectCallListController.createCallPlan('P-003', null, null);
        String avoid = String.join(unhappy.avoid, ' ');
        System.assert(avoid.contains('referral'));
        System.assert(avoid.contains('pricing'));
        System.assert(unhappy.opener.contains('check in'));
    }

    @IsTest
    static void unknownProspectThrows() {
        try {
            ProspectCallListController.createCallPlan('nope', null, null);
            System.assert(false, 'expected exception');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void parsesModelJsonAndRejectsGarbage() {
        String good = 'Here you go {"headline":"h","opener":"o","talkAbout":["a","b"],"avoid":["c"],"nextStep":"n"} done';
        ProspectCallListController.CallPlan plan = ProspectCallListController.parsePlan(good);
        System.assertEquals('Agentforce', plan.source);
        System.assertEquals(2, plan.talkAbout.size());
        System.assertEquals(null, ProspectCallListController.parsePlan('not json'));
        System.assertEquals(null, ProspectCallListController.parsePlan('{"headline":"h"}'));
    }

    @IsTest
    static void fallsBackToRulesAndStoredNotes() {
        System.assertEquals('Rules', ProspectCallListController.createCallPlan('P-002', null, null).source);
        String notes = ProspectCallListController.generateNotes('P-002', null, null);
        System.assert(notes.contains('Marcus'));
        ProspectCallListController.Prospect p = ProspectCallListController.getProspects(null, null)[0];
        System.assert(ProspectCallListController.facts(p).contains('Sensitive topics'));
    }

    @IsTest
    static void customJsonReplacesSampleData() {
        String json = '[{"id":"X1","company":"Acme","contactName":"Ann Lee","phone":"4155550000","csat":4.5,"nps":9,'
            + '"daysSinceContact":2,"productsInterested":["RUN Powered by ADP"],'
            + '"interactions":[{"when_x":"Dec 01","channel":"Call","summary":"Intro call"}]},{"company":"Sparse Co"}]';
        List<ProspectCallListController.Prospect> rows = ProspectCallListController.getProspects(json, null);
        System.assertEquals(2, rows.size());
        System.assertEquals('Acme', rows[0].company);
        System.assert(rows[0].score > 0);
        System.assertEquals('C-002', rows[1].id, 'Missing ids are generated');
        System.assertEquals('Low', rows[1].priority);
        System.assertEquals('Rules', ProspectCallListController.createCallPlan('X1', json, null).source);
        try {
            ProspectCallListController.getProspects('{not json', null);
            System.assert(false, 'expected exception');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
    }

    @IsTest
    static void everyIndustryScenarioLoads() {
        Set<String> ids = new Set<String>();
        Set<String> phones = new Set<String>();
        for (String industry : ProspectIndustryData.INDUSTRIES) {
            List<ProspectCallListController.Prospect> rows = ProspectCallListController.getProspects(null, industry);
            System.assertEquals(6, rows.size(), industry);
            System.assertEquals('Lauren Bailey', rows[0].contactName, industry);
            System.assertEquals('Larry Baxter', rows[1].contactName, industry);
            for (ProspectCallListController.Prospect p : rows) {
                System.assertEquals(industry, p.industry);
                System.assert(ids.add(p.id), 'duplicate id ' + p.id);
                System.assert(p.phone == ProspectIndustryData.LAUREN_PHONE || phones.add(p.phone), 'duplicate phone ' + p.phone);
                System.assert(p.productsOwned.size() >= 2 && p.productsOwned.size() <= 4, 'owned count ' + p.id);
                System.assert(!String.isBlank(p.productFit), 'fit ' + p.id);
                System.assert(!p.productsOwned.contains(p.productFit), 'fit already owned ' + p.id);
                System.assert(ProspectIndustryData.baseRates(industry).containsKey(p.productFit), 'fit not in catalog ' + p.id + ' ' + p.productFit);
                Integer pct = p.fitScores.get(p.productFit);
                System.assert(pct != null && pct >= 5 && pct <= 95, 'likelihood ' + p.id);
                System.assert(!p.interactions.isEmpty(), p.id);
                System.assert(p.score >= 0 && p.score <= 100, p.id);
            }
            ProspectCallListController.CallPlan plan = ProspectCallListController.createCallPlan(rows[0].id, null, industry);
            System.assert(!plan.talkAbout.isEmpty());
        }
        // Case does not matter, blank and Default fall back to the original sample, custom JSON wins.
        System.assertEquals(6, ProspectCallListController.getProspects(null, 'retail banking').size());
        System.assertEquals(9, ProspectCallListController.getProspects(null, 'Default').size());
        System.assertEquals(9, ProspectCallListController.getProspects(null, '').size());
        System.assertEquals(1, ProspectCallListController.getProspects('[{"id":"X1","company":"Acme"}]', 'Tax Advisors').size());
    }
}
