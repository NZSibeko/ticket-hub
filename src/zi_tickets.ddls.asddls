@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Interface view for ZTICKETS'
@Metadata.ignorePropagatedAnnotations: true
@VDM.viewType: #BASIC

define root view entity ZI_TICKETS
  as select from ztickets
  association [0..1] to ZI_EVENTS    as _Events    on $projection.EventId = _Events.eventid
{
      // Key fields - must match database table key structure
  key eventid        as EventId,
  key ticketcount    as TicketCount,
  key ticketstatus   as TicketStatus,
      customerid     as CustomerId,
      purchasedate   as PurchaseDate,
      eventname      as EventName,
      eventdate      as EventDate,
      eventlocation  as EventLocation,
      customername   as CustomerName,
      ticketcode     as TicketCode,
      qrcode         as QrCode,
      facedataref   as FaceDataRef,
      isused         as IsUsed,
      validationdate as ValidationDate,
      tickettype     as TicketType,
      useddate       as UsedDate,
      usedtime       as UsedTime,
      createdat      as CreatedAt,
      createdby      as CreatedBy,
      lastchangedat as LastChangedAt,
      lastchangedby as LastChangedBy,

      // Associations
      _Events
}
