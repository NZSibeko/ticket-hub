@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Projection view for zi_events'
@Metadata.ignorePropagatedAnnotations: true
@Metadata.allowExtensions: true
@ObjectModel.usageType:{
    sizeCategory: #L,
    serviceQuality: #A,
    dataClass: #MIXED
}
@UI:{
    headerInfo: {
        typeName: 'Event',
        typeNamePlural: 'Events',
        title: {
            type: #STANDARD,
            label: 'Event',
            value: 'event_name'
        }
    },
    presentationVariant: [{
        sortOrder: [{ by: 'event_date', direction: #DESC }],
        visualizations: [{ type: #AS_LINEITEM }]
    }]
}
define root view entity ZC_EVENTS provider contract transactional_query
  as projection on ZI_EVENTS
{
    // Key field - MUST be included for lineItem to work
    @UI: {
        identification: [{ position: 1, label: 'Event ID' }], 
        lineItem: [{ position: 1, label: 'Event ID' }]
    }
    key eventid,

    // Event Name - Primary information
    @UI: { 
        identification: [{ position: 10, label: 'Event Name' }],
        lineItem: [{ position: 10, label: 'Event Name', importance: #HIGH }],
        selectionField: [{ position: 10 }]
    }
    event_name,

    // Event Date - Important for sorting and filtering
    @UI: {
        identification: [{ position: 20, label: 'Event Date' }],
        lineItem: [{ position: 20, label: 'Event Date', importance: #HIGH }],
        selectionField: [{ position: 20 }]
    }
    event_date,

    // Event Time
    @UI: {
        identification: [{ position: 30, label: 'Event Time' }],
        lineItem: [{ position: 30, label: 'Event Time', importance: #MEDIUM }]
    }
    event_time,

    // Start Date
    @UI: {
        identification: [{ position: 40, label: 'Start Date' }],
        lineItem: [{ position: 40, label: 'Start Date', importance: #LOW }]
    }
    start_date,

    // End Date
    @UI: {
        identification: [{ position: 50, label: 'End Date' }],
        lineItem: [{ position: 50, label: 'End Date', importance: #LOW }],
        selectionField: [{ position: 50 }]
    }
    end_date,

    // Event Status - Important for monitoring
    @UI: {
        identification: [{ position: 60, label: 'Status' }],
        lineItem: [{ position: 60, label: 'Status', importance: #HIGH }],
        selectionField: [{ position: 60 }]
    }
    event_status,

    // Location - Key information for users
    @UI: {
        identification: [{ position: 70, label: 'Location' }],
        lineItem: [{ position: 70, label: 'Location', importance: #HIGH }],
        selectionField: [{ position: 70 }]
    }
    location,

    // Description - Show in list with lower importance
    @UI: {
        identification: [{ position: 80, label: 'Description' }],
        lineItem: [{ position: 80, label: 'Description', importance: #LOW }]
    }
    description,

    // Image URL - Hidden from list view
    @UI: {
        identification: [{ position: 90, label: 'Image URL' }],
        hidden: true
    }
    image_url,

    // Ticket Price - Important commercial information
    @UI: {
        identification: [{ position: 100, label: 'Ticket Price' }],
        lineItem: [{ position: 100, label: 'Price', importance: #MEDIUM }],
        selectionField: [{ position: 100 }]
    }
    ticket_price,

    // Max Attendees - Capacity information
    @UI: {
        identification: [{ position: 110, label: 'Max Attendees' }],
        lineItem: [{ position: 110, label: 'Capacity', importance: #MEDIUM }],
        selectionField: [{ position: 110 }]
    }
    max_attendees,

    // Current Attendees - Show current registration status
    @UI: {
        identification: [{ position: 120, label: 'Current Attendees' }],
        lineItem: [{ position: 120, label: 'Registered', importance: #MEDIUM }]
    }
    current_attendees,

    // Manager ID - Hidden from list view
    @UI.hidden: true
    manager_id,

    // Audit fields - Hidden from UI
    @UI.hidden: true
    created_at,

    @UI.hidden: true
    created_by,

    @UI.hidden: true
    last_changed_at,

    @UI.hidden: true
    last_changed_by,

    // Associations
    _Tickets
}
