@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'CDS view entity for ZEVENTS'
@Metadata.allowExtensions: true
@Metadata.ignorePropagatedAnnotations: true

define root view entity ZI_EVENTS
  as select from zevents_details
  association  [0..*] to ZI_TICKETS as _Tickets
  on $projection.eventid = _Tickets.EventId   
{
  key eventid,
      event_name,
      event_date,
      event_time,
      start_date,
      end_date,
      event_status,
      location,
      description,
      image_url,
      ticket_price,
      max_attendees,
      current_attendees,
      manager_id,
      created_at,
      created_by,
      last_changed_at,
      last_changed_by,
      
      _Tickets

}

