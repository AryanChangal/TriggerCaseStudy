/**
 * Test class for OpportunityTriggerHandler. Covers both insert and update scenarios to ensure that
 * OpportunityContactRoles are created correctly when opportunities transition to Closed Won stage.
 */
@IsTest
private class OpportunityTriggerHandlerTest {
	@TestSetup
	static void setupTestData() {
		// Create standard test accounts and contacts once
		Account acc = new Account(Name = 'Acme');
		insert acc;

		Contact contact1 = new Contact(LastName = 'Smith', AccountId = acc.Id);
		Contact contact2 = new Contact(LastName = 'Jones', AccountId = acc.Id);
		Contact contact3 = new Contact(LastName = 'Gamma', AccountId = acc.Id);
		insert new List<Contact>{ contact1, contact2, contact3 };
	}

	private static Account getAccountByName(String name) {
		return [SELECT Id FROM Account WHERE Name = :name LIMIT 1];
	}

	private static List<Contact> getContactsByAccount(Id accountId) {
		return [SELECT Id, LastName FROM Contact WHERE AccountId = :accountId ORDER BY LastName];
	}

	private static Opportunity buildOpportunity(Id accountId, String stage) {
		return new Opportunity(
			Name = 'Test Opp',
			StageName = stage,
			CloseDate = Date.today().addDays(30),
			AccountId = accountId
		);
	}

	private static List<OpportunityContactRole> getOCRs(Id oppId) {
		return [
			SELECT Id, ContactId, Role, IsPrimary
			FROM OpportunityContactRole
			WHERE OpportunityId = :oppId
		];
	}

	@IsTest
	static void handle_onAfterInsert_withStageNameAsClosedWon_shouldCreateOCRs() {
		// Given
		Account acc = getAccountByName('Acme');

		// When
		Test.startTest();
		Opportunity opp = buildOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
		insert opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> ocrs = getOCRs(opp.Id);
		Assert.areEqual(3, ocrs.size(), 'Expected 3 OCRs for 3 contacts');
		for (OpportunityContactRole ocr : ocrs) {
			Assert.areEqual(
				OpportunityTriggerHandler.FAMILY_MEMBER_ROLE,
				ocr.Role,
				'Role should be Family Member'
			);
		}
	}

	@IsTest
	static void handle_onAfterInsert_withStageNameNotClosedWon_shouldNotCreateOCRs() {
		// Given
		Account acc = getAccountByName('Acme');

		// When
		Test.startTest();
		Opportunity opp = buildOpportunity(acc.Id, 'Prospecting');
		insert opp;
		Test.stopTest();

		// Then
		Assert.areEqual(0, getOCRs(opp.Id).size(), 'No OCRs expected for non-Closed Won');
	}

	@IsTest
	static void handle_onAfterInsert_withNoContacts_shouldNotCreateOCRs() {
		// Given
		Account emptyAcc = new Account(Name = 'Empty Corp');
		insert emptyAcc;

		// When
		Test.startTest();
		Opportunity opp = buildOpportunity(emptyAcc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
		insert opp;
		Test.stopTest();

		// Then
		Assert.areEqual(0, getOCRs(opp.Id).size(), 'No OCRs expected when Account has no Contacts');
	}

	@IsTest
	static void handle_onAfterInsert_withNoAccount_shouldNotCreateOCRs() {
		// Given

		// When
		Test.startTest();
		Opportunity opp = new Opportunity(
			Name = 'No Account Opp',
			StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE,
			CloseDate = Date.today().addDays(30)
		);
		insert opp;
		Test.stopTest();

		// Then
		Assert.areEqual(0, getOCRs(opp.Id).size(), 'No OCRs expected when Opp has no Account');
	}

	@IsTest
	static void handle_onAfterInsert_withMultipleContacts_shouldCreateOCRsForAll() {
		// Given
		Account acc = getAccountByName('Acme');

		// When
		Test.startTest();
		Opportunity opp = buildOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
		insert opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> ocrs = getOCRs(opp.Id);
		Assert.areEqual(3, ocrs.size(), 'Expected 3 OCRs');
		for (OpportunityContactRole ocr : ocrs) {
			Assert.areEqual(OpportunityTriggerHandler.FAMILY_MEMBER_ROLE, ocr.Role, 'Role should be Family Member');
		}
	}

	@IsTest
	static void handle_onAfterUpdate_whenStageTransitionsToClosedWon_shouldCreateOCRs() {
		// Given
		Account acc = getAccountByName('Acme');

		Opportunity opp = buildOpportunity(acc.Id, 'Prospecting');
		insert opp;

		// When
		Test.startTest();
		opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
		update opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> ocrs = getOCRs(opp.Id);
		Assert.areEqual(3, ocrs.size(), 'Expected 3 OCRs after transitioning to Closed Won');
	}

	@IsTest
	static void handle_onAfterUpdate_withNoContacts_shouldNotCreateOCRs() {
		// Given
		Account emptyAcc = new Account(Name = 'Empty Update Test');
		insert emptyAcc;

		Opportunity opp = buildOpportunity(emptyAcc.Id, 'Prospecting');
		insert opp;

		// When
		Test.startTest();
		opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
		update opp;
		Test.stopTest();

		// Then
		Assert.areEqual(0, getOCRs(opp.Id).size(), 'No OCRs expected when Account has no Contacts');
	}

	@IsTest
	static void handle_onAfterUpdate_whenAlreadyClosedWon_shouldNotCreateDuplicates() {
		// Given
		Account acc = getAccountByName('Acme');

		Opportunity opp = buildOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
		insert opp;
		Assert.areEqual(3, getOCRs(opp.Id).size(), 'Expected 3 OCRs after initial insert');

		// When
		Test.startTest();
		opp.Description = 'Re-saving without stage change';
		update opp;
		Test.stopTest();

		// Then
		Assert.areEqual(3, getOCRs(opp.Id).size(), 'No duplicate OCRs expected on re-save');
	}

	@IsTest
	static void handle_onAfterUpdate_whenMovedAwayFromClosedWon_shouldNotCreateOCRs() {
		// Given
		Account acc = getAccountByName('Acme');

		Opportunity opp = buildOpportunity(acc.Id, 'Prospecting');
		insert opp;

		// When
		Test.startTest();
		opp.StageName = 'Needs Analysis';
		update opp;
		Test.stopTest();

		// Then
		Assert.areEqual(
			0,
			getOCRs(opp.Id).size(),
			'No OCRs expected when not transitioning to Closed Won'
		);
	}

	@IsTest
	static void handle_onAfterUpdate_withExistingPrimaryDifferentRole_shouldCreateNewOCRs() {
		// Given
		Account acc = getAccountByName('Acme');
		List<Contact> contacts = getContactsByAccount(acc.Id);
		Contact contact1 = contacts[0];
		Contact contact2 = contacts[1];

		Opportunity opp = buildOpportunity(acc.Id, 'Prospecting');
		insert opp;
		insert new OpportunityContactRole(
			OpportunityId = opp.Id,
			ContactId = contact1.Id,
			Role = 'Decision Maker',
			IsPrimary = true
		);

		// When
		Test.startTest();
		opp.StageName = OpportunityTriggerHandler.CLOSED_WON_STAGE;
		update opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> allOCRs = getOCRs(opp.Id);
		Assert.areEqual(
			4,
			allOCRs.size(),
			'Expected 4 OCRs total (1 existing Decision Maker + 3 new Family Member)'
		);
		Integer familyMemberCount = 0;
		for (OpportunityContactRole ocr : allOCRs) {
			if (ocr.Role == OpportunityTriggerHandler.FAMILY_MEMBER_ROLE) {
				familyMemberCount++;
			}
		}
		Assert.areEqual(3, familyMemberCount, 'Expected 3 new Family Member OCRs');
	}

    @IsTest
	static void handle_onAfterUpdate_whenUpdatingAccountOnOpportunity_shouldDeleteExistingOCRs() {
		// Given
        Account acc = getAccountByName('Acme');
        Account acc1 = new Account(Name = 'Lakme');
		insert acc1;
        Opportunity opp = buildOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;
        List<OpportunityContactRole> newOCRs = getOCRs(opp.Id);
        Assert.areEqual(
            3,
            newOCRs.size(),
            'New OCR Count should be 3');

		// When
		Test.startTest();
		opp.AccountId = acc1.Id;
		update opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> ocrs = getOCRs(opp.Id);
		Assert.areEqual(
			0,
			ocrs.size(),
			'Expected 0 OCRs: Deleting the existing OCRs'
		);
	}

	@IsTest
	static void handle_onAfterUpdate_withStageNameChangedForOpporunity_shouldDeleteExistingOCRs() {
		// Given
        Account acc = getAccountByName('Acme');
        Opportunity opp = buildOpportunity(acc.Id, OpportunityTriggerHandler.CLOSED_WON_STAGE);
        insert opp;
        List<OpportunityContactRole> newOCRs = getOCRs(opp.Id);
        Assert.areEqual(
            3,
            newOCRs.size(),
            'New OCR Count should be 3');

		// When
		Test.startTest();
		opp.StageName = 'Closed Lost';
		update opp;
		Test.stopTest();

		// Then
		List<OpportunityContactRole> updatedOCRs = getOCRs(opp.Id);
		Assert.areEqual(
			0,
			updatedOCRs.size(),
			'Expected 0 OCRs: deleting the existings OCRs'
		);
	}
}