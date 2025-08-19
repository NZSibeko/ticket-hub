@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Projection view for Event Tickets'
@Metadata.ignorePropagatedAnnotations: true
@Metadata.allowExtensions: true
@ObjectModel.usageType:{
    sizeCategory: #L,
    serviceQuality: #A,
    dataClass: #MIXED
}
@UI:{
    headerInfo: {
        typeName: 'Ticket',
        typeNamePlural: 'Tickets',
        title: {
            type: #STANDARD,
            label: 'Ticket',
            value: 'TicketCode'
        }
    }
}
define root view entity ZC_TICKETS provider contract transactional_query
as projection on ZI_TICKETS as Tickets
{
    // Key fields - must be contiguous and first
    
    @UI: { 
        identification: [{position: 10, label: 'EventId'}], 
        lineItem: [{position: 10, label: 'EventId'}]
    }
    key EventId,

    @UI: {
        identification: [{position: 20, label: 'TicketCount'}], 
        lineItem: [{position: 20,  label: 'TicketCount'}]
    }
    key TicketCount,

    @UI: {
        identification: [{position: 30}], 
        lineItem: [{position: 30}]
    }
    key TicketStatus,

    @UI: {
        identification: [{position: 40, label: 'CustomerId' }],
        lineItem: [{position: 40, label: 'CustomerId' }],
        selectionField: [{position: 30}]
    }
    key CustomerId,

    @UI: {
        identification: [{position: 50}],
        lineItem: [{position: 50}],
        selectionField: [{position: 40}]
    }
    key PurchaseDate,

    // Non-key fields - ordered logically
    @UI: {
        identification: [{position: 60}], 
        lineItem: [{position: 60}]
    }
    TicketCode,

    @UI: {
        identification: [{position: 70}], 
        lineItem: [{position: 70}]
    }
    QrCode,

    @UI: {
        identification: [{position: 80}],
        lineItem: [{position: 80}],
        selectionField: [{position: 50}]
    }
    CustomerName,

    @UI: {
        identification: [{position: 90}],
        lineItem: [{position: 90}],
        selectionField: [{position: 60}]
    }
    TicketType,

    // Event information
    @UI: {
        identification: [{position: 100, label: 'Event Name'}],
        lineItem: [{position: 100, label: 'Event Name'}]
    }
    EventName,

    @UI: {
        identification: [{position: 110, label: 'Event Date'}],
        lineItem: [{position: 110, label: 'Event Date'}]
    }
    EventDate,

    @UI: {
        identification: [{position: 120, label: 'Event Location'}],
        lineItem: [{position: 120, label: 'Event Location'}]
    }
    EventLocation,

    // Usage information
    @UI: {
        identification: [{position: 130, label: 'Used'}],
        lineItem: [{position: 130, label: 'Used', importance: #MEDIUM}]
    }
    IsUsed,

    @UI: {
        identification: [{position: 140, label: 'Validation Date'}],
        lineItem: [{position: 140, label: 'Validation Date', importance: #LOW}]
    }
    ValidationDate,

    // Technical fields - hidden from UI
    @UI.hidden: true
    FaceDataRef,

    @UI.hidden: true
    UsedDate,

    @UI.hidden: true
    UsedTime,

    @UI.hidden: true
    CreatedAt,

    @UI.hidden: true
    CreatedBy,

    @UI.hidden: true
    LastChangedAt,

    @UI.hidden: true
    LastChangedBy,

    // Associations
    //_Events,
    _Customers
}
