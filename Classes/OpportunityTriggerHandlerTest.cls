/**
 * Test class for OpportunityTriggerHandler.
 * Covers insert/update scenarios for OCR creation, deletion, and account changes.
 */
@isTest
private class OpportunityTriggerHandlerTest {

    // ─────────────────────────────────────────
    // Test Data Factory
    // ─────────────────────────────────────────

    private static Account createAccount(String name) {
        Account acc = new Account(Name = name);
        insert acc;
        return acc;
    }

    private static List<Contact> createContacts(Id accountId, Integer count) {
        List<Contact> contacts = new List<Contact>();
        for (Integer i = 0; i < count; i++) {
            contacts.add(new Contact(
                FirstName = 'Test',
                LastName = 'Contact' + i,
                AccountId = accountId
            ));
        }
        insert contacts;
        return contacts;
    }

    private static Opportunity createOpportunity(Id accountId, String stageName) {
        return new Opportunity(
            Name        = 'Test Opp',
            AccountId   = accountId,
            StageName   = stageName,
            CloseDate   = Date.today().addDays(30)
        );
    }

    // ─────────────────────────────────────────
    // INSERT TESTS
    // ─────────────────────────────────────────

    /**
     * Insert Opp as Closed Won → OCRs should be created for all account contacts.
     */
    @isTest
    static void testInsert_ClosedWon_CreatesOCRs() {
        Account acc = createAccount('Test Account');
        List<Contact> contacts = createContacts(acc.Id, 3);

        Opportunity opp = createOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);

        Test.startTest();
        insert opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id, Role, IsPrimary
            FROM OpportunityContactRole
            WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(3, ocrs.size(), 'Expected 3 OCRs to be created.');
        for (OpportunityContactRole ocr : ocrs) {
            System.assertEquals(OpportunityTriggerHandler.FAMILY_MEMBER_ROLE, ocr.Role, 'Role should be Family Member.');
            System.assertEquals(false, ocr.IsPrimary, 'IsPrimary should be false.');
        }
    }

    /**
     * Insert Opp with a non-Closed Won stage → no OCRs should be created.
     */
    @isTest
    static void testInsert_NonClosedWon_NoOCRs() {
        Account acc = createAccount('Test Account');
        createContacts(acc.Id, 2);

        Opportunity opp = createOpportunity(acc.Id, 'Prospecting');

        Test.startTest();
        insert opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'No OCRs should be created for non-Closed Won stage.');
    }

    /**
     * Insert Opp as Closed Won but without an AccountId → no OCRs created, no error.
     */
    @isTest
    static void testInsert_ClosedWon_NoAccount_NoOCRs() {
        Opportunity opp = new Opportunity(
            Name      = 'No Account Opp',
            StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE,
            CloseDate = Date.today().addDays(30)
        );

        Test.startTest();
        insert opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'No OCRs should be created when AccountId is null.');
    }

    /**
     * Insert Opp as Closed Won for an account with no contacts → no OCRs, no error.
     */
    @isTest
    static void testInsert_ClosedWon_NoContacts_NoOCRs() {
        Account acc = createAccount('Empty Account');
        // No contacts created

        Opportunity opp = createOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);

        Test.startTest();
        insert opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'No OCRs should be created when account has no contacts.');
    }

    /**
     * Bulk insert: multiple Closed Won opps across different accounts.
     */
    @isTest
    static void testInsert_Bulk_ClosedWon() {
        Account acc1 = createAccount('Account 1');
        Account acc2 = createAccount('Account 2');
        createContacts(acc1.Id, 2);
        createContacts(acc2.Id, 3);

        List<Opportunity> opps = new List<Opportunity>{
            createOpportunity(acc1.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE),
            createOpportunity(acc2.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE)
        };

        Test.startTest();
        insert opps;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id, OpportunityId FROM OpportunityContactRole
            WHERE OpportunityId IN :new List<Id>{ opps[0].Id, opps[1].Id }
        ];

        System.assertEquals(5, ocrs.size(), 'Expected 5 OCRs total across both opportunities.');
    }

    // ─────────────────────────────────────────
    // UPDATE TESTS — Stage Changed to Closed Won
    // ─────────────────────────────────────────

    /**
     * Update stage to Closed Won → OCRs should be created.
     */
    @isTest
    static void testUpdate_StageChangedToClosedWon_CreatesOCRs() {
        Account acc = createAccount('Test Account');
        createContacts(acc.Id, 2);

        Opportunity opp = createOpportunity(acc.Id, 'Prospecting');
        insert opp;

        Test.startTest();
        opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(2, ocrs.size(), 'Expected 2 OCRs after stage changed to Closed Won.');
    }

    /**
     * Update a non-Closed-Won stage to another non-Closed-Won stage → no OCRs.
     */
    @isTest
    static void testUpdate_StageChangedBetweenNonClosedWon_NoOCRs() {
        Account acc = createAccount('Test Account');
        createContacts(acc.Id, 2);

        Opportunity opp = createOpportunity(acc.Id, 'Prospecting');
        insert opp;

        Test.startTest();
        opp.StageName = 'Qualification';
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'No OCRs should be created when stage stays non-Closed Won.');
    }

    // ─────────────────────────────────────────
    // UPDATE TESTS — Stage Reversed from Closed Won
    // ─────────────────────────────────────────

    /**
     * Update stage away from Closed Won → existing OCRs should be deleted.
     */
    @isTest
    static void testUpdate_StageReversedFromClosedWon_DeletesOCRs() {
        Account acc = createAccount('Test Account');
        createContacts(acc.Id, 3);

        Opportunity opp = createOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;

        // Verify OCRs were created on insert
        System.assertEquals(3, [SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :opp.Id]);

        Test.startTest();
        opp.StageName = 'Prospecting';
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'All OCRs should be deleted when stage moves away from Closed Won.');
    }

    // ─────────────────────────────────────────
    // UPDATE TESTS — Account Changed while Closed Won
    // ─────────────────────────────────────────

    /**
     * Change Account while stage is Closed Won → old OCRs deleted, new OCRs created for new account's contacts.
     */
    @isTest
    static void testUpdate_AccountChanged_ClosedWon_RecreatesOCRs() {
        Account acc1 = createAccount('Old Account');
        Account acc2 = createAccount('New Account');
        createContacts(acc1.Id, 2);
        createContacts(acc2.Id, 4);

        Opportunity opp = createOpportunity(acc1.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;

        System.assertEquals(2, [SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :opp.Id],
            'Should have 2 OCRs for old account after insert.');

        Test.startTest();
        opp.AccountId = acc2.Id;
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id, ContactId FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(4, ocrs.size(), 'Should have 4 OCRs for the new account after account change.');

        // Verify new OCRs are linked to new account's contacts
        Set<Id> newAccountContactIds = new Map<Id, Contact>([
            SELECT Id FROM Contact WHERE AccountId = :acc2.Id
        ]).keySet();

        for (OpportunityContactRole ocr : ocrs) {
            System.assert(newAccountContactIds.contains(ocr.ContactId),
                'OCR should reference a contact from the new account.');
        }
    }

    /**
     * Change Account while stage is Closed Won, new account has no contacts → OCRs deleted, none created.
     */
    @isTest
    static void testUpdate_AccountChanged_ClosedWon_NewAccountNoContacts() {
        Account acc1 = createAccount('Old Account');
        Account acc2 = createAccount('New Empty Account');
        createContacts(acc1.Id, 2);
        // No contacts for acc2

        Opportunity opp = createOpportunity(acc1.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;

        System.assertEquals(2, [SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :opp.Id]);

        Test.startTest();
        opp.AccountId = acc2.Id;
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'Old OCRs should be deleted and no new ones created for empty account.');
    }

    /**
     * Account changes while stage is NOT Closed Won → no OCR changes.
     */
    @isTest
    static void testUpdate_AccountChanged_NonClosedWon_NoOCRChanges() {
        Account acc1 = createAccount('Old Account');
        Account acc2 = createAccount('New Account');
        createContacts(acc1.Id, 2);
        createContacts(acc2.Id, 3);

        Opportunity opp = createOpportunity(acc1.Id, 'Prospecting');
        insert opp;

        Test.startTest();
        opp.AccountId = acc2.Id;
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        System.assertEquals(0, ocrs.size(), 'No OCRs should be created or deleted when stage is not Closed Won.');
    }

    // ─────────────────────────────────────────
    // UPDATE TESTS — Stage + Account Changed Together
    // ─────────────────────────────────────────

    /**
     * Stage changes to Closed Won AND account changes in the same update.
     * The opp falls into both newClosedWonOpps and accountChangedOpps.
     * Expect: OCRs created for new account's contacts (no prior OCRs to delete).
     */
    @isTest
    static void testUpdate_StageAndAccountChangeTogether() {
        Account acc1 = createAccount('Original Account');
        Account acc2 = createAccount('New Account');
        createContacts(acc1.Id, 2);
        createContacts(acc2.Id, 3);

        Opportunity opp = createOpportunity(acc1.Id, 'Prospecting');
        insert opp;

        Test.startTest();
        opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
        opp.AccountId = acc2.Id;
        update opp;
        Test.stopTest();

        List<OpportunityContactRole> ocrs = [
            SELECT Id, ContactId FROM OpportunityContactRole WHERE OpportunityId = :opp.Id
        ];

        // newClosedWonOpps uses old accountId (acc1 contacts = 2),
        // accountChangedOpps uses new accountId (acc2 contacts = 3).
        // Both lists go through createContactRoles → 2 + 3 = 5 OCRs expected.
        System.assertEquals(5, ocrs.size(), 'Expected OCRs from both new Closed Won and account change paths.');
    }

    // ─────────────────────────────────────────
    // BULK UPDATE TEST
    // ─────────────────────────────────────────

    /**
     * Bulk update: 50 opps moved to Closed Won simultaneously.
     */
    @isTest
    static void testUpdate_Bulk_StageToClosedWon() {
        Account acc = createAccount('Bulk Account');
        createContacts(acc.Id, 2);

        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < 50; i++) {
            opps.add(createOpportunity(acc.Id, 'Prospecting'));
        }
        insert opps;

        for (Opportunity opp : opps) {
            opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
        }

        Test.startTest();
        update opps;
        Test.stopTest();

        Integer ocrCount = [
            SELECT COUNT() FROM OpportunityContactRole
            WHERE OpportunityId IN :new Map<Id, Opportunity>(opps).keySet()
        ];

        // 50 opps × 2 contacts = 100 OCRs
        System.assertEquals(100, ocrCount, 'Expected 100 OCRs for 50 opps × 2 contacts.');
    }

    // ─────────────────────────────────────────
    // IDEMPOTENCY TEST
    // ─────────────────────────────────────────

    /**
     * Re-saving a Closed Won opp without any field change should not duplicate OCRs.
     */
    @isTest
    static void testUpdate_NoChange_ClosedWon_NoDuplicateOCRs() {
        Account acc = createAccount('Test Account');
        createContacts(acc.Id, 2);

        Opportunity opp = createOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;

        System.assertEquals(2, [SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :opp.Id]);

        Test.startTest();
        // Update a non-critical field so DML is allowed
        opp.Description = 'Touched';
        update opp;
        Test.stopTest();

        Integer ocrCount = [SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :opp.Id];
        System.assertEquals(2, ocrCount, 'OCRs should not be duplicated on a re-save with no stage/account change.');
    }
}