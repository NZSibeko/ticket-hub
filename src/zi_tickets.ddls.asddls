@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Interface view for ZTICKETS'
@Metadata.ignorePropagatedAnnotations: true
@VDM.viewType: #BASIC

define root view entity ZI_TICKETS
  as select from ztickets
  association [0..1] to ZI_EVENTS    as _Events    on $projection.EventId = _Events.eventid
  association [0..1] to ZI_CUSTOMERS as _Customers on $projection.CustomerId = _Customers.CustomerId
{
      // Key fields - must match database table key structure
  key event_id        as EventId,
  key ticket_count    as TicketCount,
  key ticket_status   as TicketStatus,
  key customer_id     as CustomerId,
  key purchase_date   as PurchaseDate,
      // Non-key fields
      event_name      as EventName,
      event_date      as EventDate,
      event_location  as EventLocation,
      customer_name   as CustomerName,
      ticket_code     as TicketCode,
      qr_code         as QrCode,
      face_data_ref   as FaceDataRef,
      is_used         as IsUsed,
      validation_date as ValidationDate,
      ticket_type     as TicketType,
      used_date       as UsedDate,
      used_time       as UsedTime,
      created_at      as CreatedAt,
      created_by      as CreatedBy,
      last_changed_at as LastChangedAt,
      last_changed_by as LastChangedBy,

      // Associations
      _Events,
      _Customers
}
