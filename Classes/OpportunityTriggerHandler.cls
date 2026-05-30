/**
 * Handles the trigger logic for Opportunity.
 */
public with sharing class OpportunityTriggerHandler {

    @TestVisible
	private static final String CLOSED_WON_STAGE = 'Closed Won';
	@TestVisible
	private static final String FAMILY_MEMBER_ROLE = 'Family Member';

    /**
	 * Handles the trigger events for Opportunity.
	 * No need to add a check for isAfter because this trigger only handles after events.
	 */
	public static void handle() {
		if (Trigger.isInsert) {
			onAfterInsert((List<Opportunity>) Trigger.new);
		} else if (Trigger.isUpdate) {
			onAfterUpdate((List<Opportunity>) Trigger.new, (Map<Id, Opportunity>) Trigger.oldMap);
		}
	}
    
    /**
	 * When an Opportunity is created with stage name as Closed Won,
	 * this method will find all contacts related to the opportunity's account and
	 * create an OpportunityContactRole with the role of "Family Member" for each contact.
	 */
    private static void onAfterInsert(List<Opportunity> newList) {
        if (!Schema.sObjectType.OpportunityContactRole.isCreateable()
			|| !Schema.sObjectType.Contact.isQueryable()) {
			throw new SecurityException('Insufficient permissions to create OpportunityContactRole or query Contact records.');
		}

        List<Opportunity> newClosedWonOpps = new List<Opportunity>();
        for (Opportunity opp : newList) {
            if (opp.StageName == CLOSED_WON_STAGE && opp.AccountId != null) {
                newClosedWonOpps.add(opp);
            }
        }
        createContactRoles(newClosedWonOpps);
    }
    
    /**
	 * When an Opportunity's stage name is updated to Closed Won,
	 * this method will find all contacts related to the opportunity's account and
	 * create an OpportunityContactRole with the role of "Family Member" for each contact.
	 */
    private static void onAfterUpdate(List<Opportunity> newList, Map<Id, Opportunity> oldMap) {
        if (!Schema.sObjectType.OpportunityContactRole.isCreateable()
            || !Schema.sObjectType.OpportunityContactRole.isDeletable()
            || !Schema.sObjectType.Contact.isQueryable()) {
            throw new SecurityException('Insufficient permissions to create/delete OpportunityContactRole or query Contact records.');
        }

        List<Opportunity> newClosedWonOpps = new List<Opportunity>();
        List<Opportunity> accountChangedOpps = new List<Opportunity>();
        List<Opportunity> stageReversedOpps = new List<Opportunity>();
        
        for (Opportunity opp : newList) {
            Opportunity oldOpp = oldMap.get(opp.Id);
            
            Boolean nowClosedWon = (opp.StageName == CLOSED_WON_STAGE);
            Boolean wasClosedWon = (oldOpp.StageName == CLOSED_WON_STAGE);
            Boolean accountChanged = (opp.AccountId != oldOpp.AccountId);
            
            // If Stage changed to Closed Won → add OCRs
            if (nowClosedWon && !wasClosedWon && opp.AccountId != null) {
                newClosedWonOpps.add(opp);
            }
            
            // If Account changed while Closed Won : delete old ocr + add new OCRs
            if (nowClosedWon && accountChanged) {
                accountChangedOpps.add(opp);
            }
            
            // If Stage changed from Closed Won : delete OCRs
            if (!nowClosedWon && wasClosedWon) {
                stageReversedOpps.add(opp);
            }
        }
        
        // Delete old OCRs - Deletion Comes first
        List<Opportunity> oppsToDeleteOCRs = new List<Opportunity>();
        oppsToDeleteOCRs.addAll(stageReversedOpps);
        oppsToDeleteOCRs.addAll(accountChangedOpps);
        deleteContactRoles(oppsToDeleteOCRs);
        
        // Add new OCRs for Closed Won or changed Account
        List<Opportunity> oppsToInsertOCRs = new List<Opportunity>();
        oppsToInsertOCRs.addAll(newClosedWonOpps);
        oppsToInsertOCRs.addAll(accountChangedOpps);
        createContactRoles(oppsToInsertOCRs);
    }
    
    // Create OCRs for all Contacts under Account
    private static void createContactRoles(List<Opportunity> closedWonOpportunities) {
        if (closedWonOpportunities.isEmpty()) return;
        
        Set<Id> accountIds = new Set<Id>();
        for (Opportunity opp : closedWonOpportunities) {
            if (opp.AccountId != null)
                accountIds.add(opp.AccountId);
        }
        
        Map<Id, Set<Id>> accountIdWithContactIds = new Map<Id, Set<Id>>();
        List<Contact> contactList = [SELECT Id, AccountId FROM Contact WHERE AccountId IN :accountIds];
        for (Contact con : contactList ){
            if (!accountIdWithContactIds.containsKey(con.AccountId)) {
                accountIdWithContactIds.put(con.AccountId, new Set<Id>());
            }
            accountIdWithContactIds.get(con.AccountId).add(con.Id);
        }
        
        List<OpportunityContactRole> ocrInsertList = new List<OpportunityContactRole>();
        for (Opportunity opp : closedWonOpportunities) {
            Set<Id> contactIds = accountIdWithContactIds.get(opp.AccountId);
            if (contactIds != null) {
                for (Id contactId : contactIds) {
                    ocrInsertList.add(new OpportunityContactRole(
                        OpportunityId = opp.Id,
                        ContactId = contactId,
                        Role = FAMILY_MEMBER_ROLE,
                        IsPrimary = false
                    ));
                }
            }
        }
        try{
            if (!ocrInsertList.isEmpty()) {
                insert ocrInsertList;
            }
        } catch(Exception e) {
            System.debug('Error Message: '+e.getMessage());
            //Log error, handle
        }
        
    }
    
    // Delete OCRs for given Opportunities
    private static void deleteContactRoles(List<Opportunity> oppList) {
        if (oppList.isEmpty()) return;
        
        Set<Id> oppIdsToDelete = new Set<Id>();
        for (Opportunity opp : oppList) {
            oppIdsToDelete.add(opp.Id);
        }

        try{
            List<OpportunityContactRole> ocrToDelete = [SELECT Id FROM OpportunityContactRole WHERE OpportunityId IN :oppIdsToDelete];
            
            if (!ocrToDelete.isEmpty()) {
                delete ocrToDelete;
            }
        } catch(Exception e) {
            System.debug('Error Message: '+e.getMessage());
            //Log error, handle
        }  
    }
}