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
    },
    presentationVariant: [{
        sortOrder: [{ by: 'PurchaseDate', direction: #DESC }],
        visualizations: [{ type: #AS_LINEITEM }]
    }]
}
define root view entity ZC_TICKETS provider contract transactional_query
  as projection on ZI_TICKETS as Tickets
{
    // Key fields - must be contiguous and first
    @EndUserText.label: 'Event ID'
    @UI: {
        identification: [{position: 10, label: 'Event ID'}],
        lineItem: [{position: 10, label: 'Event ID'}]
    }
    key EventId,

    @EndUserText.label: 'Ticket Count'
    @UI: {
        identification: [{position: 20, label: 'Ticket Count'}],
        lineItem: [{position: 20, label: 'Ticket Count'}]
    }
    key TicketCount,

    @EndUserText.label: 'Ticket Status'
    @UI: {
        identification: [{position: 30, label: 'Status'}],
        lineItem: [{position: 30, label: 'Status'}]
    }
    key TicketStatus,

    @EndUserText.label: 'Customer ID'
    @UI: {
        identification: [{position: 40, label: 'Customer ID'}],
        lineItem: [{position: 40, label: 'Customer ID'}],
        selectionField: [{position: 30}]
    }
    CustomerId,

    @EndUserText.label: 'Ticket Code'
    @UI: {
        identification: [{position: 60, label: 'Ticket Code'}],
        lineItem: [{position: 60, label: 'Ticket Code'}]
    }
    TicketCode,

    // Non-key fields - ordered logically
    @EndUserText.label: 'Purchase Date'
    @UI: {
        identification: [{position: 50, label: 'Purchase Date'}],
        lineItem: [{position: 50, label: 'Purchase Date'}],
        selectionField: [{position: 40}]
    }
    PurchaseDate,

    @EndUserText.label: 'QR Code'
    @UI: {
        identification: [{position: 70, label: 'QR Code'}],
        lineItem: [{position: 70, label: 'QR Code'}]
    }
    QrCode,

    @EndUserText.label: 'Customer Name'
    @UI: {
        identification: [{position: 80, label: 'Customer Name'}],
        lineItem: [{position: 80, label: 'Customer Name'}],
        selectionField: [{position: 50}]
    }
    CustomerName,

    @EndUserText.label: 'Ticket Type'
    @UI: {
        identification: [{position: 90, label: 'Ticket Type'}],
        lineItem: [{position: 90, label: 'Ticket Type'}],
        selectionField: [{position: 60}]
    }
    TicketType,

    // Event information
    @EndUserText.label: 'Event Name'
    @UI: {
        identification: [{position: 100, label: 'Event Name'}],
        lineItem: [{position: 100, label: 'Event Name'}]
    }
    EventName,

    @EndUserText.label: 'Event Date'
    @UI: {
        identification: [{position: 110, label: 'Event Date'}],
        lineItem: [{position: 110, label: 'Event Date'}]
    }
    EventDate,

    @EndUserText.label: 'Event Location'
    @UI: {
        identification: [{position: 120, label: 'Event Location'}],
        lineItem: [{position: 120, label: 'Event Location'}]
    }
    EventLocation,

    // Usage information
    @EndUserText.label: 'Used'
    @UI: {
        identification: [{position: 130, label: 'Used'}],
        lineItem: [{position: 130, label: 'Used', importance: #MEDIUM}]
    }
    IsUsed,

    @EndUserText.label: 'Validation Date'
    @UI: {
        identification: [{position: 140, label: 'Validation Date'}],
        lineItem: [{position: 140, label: 'Validation Date', importance: #LOW}]
    }
    ValidationDate,

    // Technical fields - hidden from UI
    @EndUserText.label: 'Face Data Reference'
    @UI.hidden: true
    FaceDataRef,

    @EndUserText.label: 'Used Date'
    @UI.hidden: true
    UsedDate,

    @EndUserText.label: 'Used Time'
    @UI.hidden: true
    UsedTime,

    @EndUserText.label: 'Created At'
    @UI.hidden: true
    CreatedAt,

    @EndUserText.label: 'Created By'
    @UI.hidden: true
    CreatedBy,

    @EndUserText.label: 'Last Changed At'
    @UI.hidden: true
    LastChangedAt,

    @EndUserText.label: 'Last Changed By'
    @UI.hidden: true
    LastChangedBy

    // Associations
    //_Events,

}
