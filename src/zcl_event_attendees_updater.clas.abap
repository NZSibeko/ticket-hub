CLASS zcl_event_attendees_updater DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_ticket_key,
         ticket_id TYPE zticket-id,  " Or the actual type of your ticket ID
       END OF ty_ticket_key.

    TYPES: tt_ticket_keys TYPE STANDARD TABLE OF ty_ticket_key WITH EMPTY KEY.

    CLASS-METHODS:
        get_instance RETURNING VALUE(ro_instance) TYPE REF TO zcl_event_attendees_updater,
        update_for_ticket_change IMPORTING ticket_ids TYPE tt_ticket_keys,
        update_from_bimp_keys IMPORTING keys TYPE ANY TABLE.

  PROTECTED SECTION.
  PRIVATE SECTION.
    CLASS-DATA: go_instance TYPE REF TO zcl_event_attendees_updater.

ENDCLASS.



CLASS ZCL_EVENT_ATTENDEES_UPDATER IMPLEMENTATION.


  METHOD get_instance.

    IF go_instance IS NOT BOUND.
      go_instance = NEW #( ).
    ENDIF.
    ro_instance = go_instance.

  ENDMETHOD.


  METHOD update_for_ticket_change.

   " Method 1: Direct approach with ticket IDs
   IF lines( ticket_ids ) = 0.
    RETURN.
   ENDIF.

   " Read tickets using the provided IDs
   " Note: Adjust the key structure based on your actual ZI_TICKETS definition
   READ ENTITIES OF zi_tickets IN LOCAL MODE
    ENTITY Tickets
    FIELDS ( eventid )
    WITH VALUE #( FOR id IN ticket_ids ( ticketcode = id ) )
    RESULT DATA(tickets)
    FAILED DATA(failed_tickets).

   " Extract unique event IDs
   DATA: event_ids TYPE RANGE OF z_event_id,
         event_id_wa LIKE LINE OF event_ids. " Adjust length as needed

   LOOP AT tickets INTO DATA(ticket) WHERE EventId IS NOT INITIAL.
    event_id_wa-sign = 'I'.
    event_id_wa-option = 'EQ'.
    event_id_wa-low = ticket-eventid.
    CLEAR event_id_wa-sign.

    READ TABLE event_ids TRANSPORTING NO FIELDS
     WITH KEY table_line = ticket-eventid.
     IF sy-subrc <> 0.
      APPEND ticket-eventid TO event_ids.
     ENDIF.
   ENDLOOP.

   SORT event_ids.
   DELETE ADJACENT DUPLICATES FROM event_ids.

   " Count tickets per event using SQL aggregation
   SELECT eventid, COUNT(*) AS attendee_count
     FROM zi_tickets
    WHERE eventid IN @event_ids
      AND EventId IS NOT INITIAL
    GROUP BY eventid
    INTO TABLE @DATA(ticket_count).

  " Build updated structure
    DATA: event_updates TYPE TABLE FOR UPDATE zi_events.

    LOOP AT ticket_count INTO DATA(count_entry).
     APPEND VALUE #(
            EventId = count_entry-eventid
            current_attendees = count_entry-attendee_count
            ) TO event_updates.

     MODIFY ENTITIES OF zi_events IN LOCAL MODE
      ENTITY Events
      UPDATE FIELDS ( current_attendees )
      WITH event_updates
      FAILED DATA(failed_updates)
      REPORTED DATA(reported_updates).

    ENDLOOP.

  ENDMETHOD.


  METHOD update_from_bimp_keys.
  ENDMETHOD.
ENDCLASS.
