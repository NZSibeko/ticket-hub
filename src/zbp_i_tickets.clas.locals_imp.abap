CLASS lhc_Tickets DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PUBLIC SECTION.

    INTERFACES if_abap_behv.

    " Constants for tickets status
    CONSTANTS: BEGIN OF gc_ticket_status,
                 active    TYPE string VALUE 'ACTIVE',
                 used      TYPE string VALUE 'USED',
                 cancelled TYPE string VALUE 'CANCELLED',
                 expired   TYPE string VALUE 'EXPIRED',
               END OF gc_ticket_status.

    " Constants for ticket type
    CONSTANTS: BEGIN OF gc_ticket_type,
                 standard TYPE string VALUE 'STANDARD',
                 vip      TYPE string VALUE 'VIP',
                 premium  TYPE string VALUE 'PREMIUM',
               END OF gc_ticket_type.

  PRIVATE SECTION.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Tickets RESULT result.

    METHODS AdditionalSave FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~AdditionalSave.

    METHODS bulk_create_tickets FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~bulk_create_tickets RESULT result.

    METHODS CancelTicket FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~CancelTicket RESULT result.

    METHODS create_tickets FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~create_tickets RESULT result.

    METHODS generate_qr_code FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~generate_qr_code RESULT result.

    METHODS generate_ticket_code FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~generate_ticket_code RESULT result.

    METHODS NavigateToEvent FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~NavigateToEvent RESULT result.

    METHODS regenerate_codes FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~regenerate_codes RESULT result.

    METHODS ValidateTicket FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~ValidateTicket RESULT result.

    METHODS enrich_event_data FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Tickets~enrich_event_data.

    METHODS generate_unique_keys FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Tickets~generate_unique_keys.

    METHODS set_initial_values FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Tickets~set_initial_values.

    METHODS update_attendees FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Tickets~update_attendees.

    METHODS set_timestamps FOR DETERMINE ON SAVE
      IMPORTING keys FOR Tickets~set_timestamps.

    METHODS validate_business_rules FOR VALIDATE ON SAVE
      IMPORTING keys FOR Tickets~validate_business_rules.

    METHODS validate_customer_exists FOR VALIDATE ON SAVE
      IMPORTING keys FOR Tickets~validate_customer_exists.

    METHODS validate_event_exists FOR VALIDATE ON SAVE
      IMPORTING keys FOR Tickets~validate_event_exists.

    METHODS validate_ticket_data FOR VALIDATE ON SAVE
      IMPORTING keys FOR Tickets~validate_ticket_data.

    METHODS validate_unique_combination FOR VALIDATE ON SAVE
      IMPORTING keys FOR Tickets~validate_unique_combination.

    " Helper methods
    METHODS generate_ticket_code_internal
      IMPORTING
                VALUE(iv_event_id)    TYPE zi_tickets-EventId
      RETURNING VALUE(rv_ticket_code) TYPE string
      RAISING   cx_uuid_error cx_sy_conversion_error.

    METHODS generate_qr_code_internal
      IMPORTING
                VALUE(iv_ticket_code) TYPE zi_qr_code
      RETURNING VALUE(rv_qr_code)     TYPE xstring
      RAISING   cx_uuid_error cx_sy_conversion_error
                cx_http_dest_provider_error.

ENDCLASS.

CLASS lhc_Tickets IMPLEMENTATION.

  METHOD get_global_authorizations.
  ENDMETHOD.

  METHOD AdditionalSave.
  ENDMETHOD.

  METHOD bulk_create_tickets.
    " Implementation for bulk ticket creation
    DATA: lt_create TYPE TABLE FOR CREATE zi_tickets,
          ls_create TYPE STRUCTURE FOR CREATE zi_tickets.

    LOOP AT keys INTO DATA(ls_key).
      DATA(ls_param) = ls_key-%param.

      " Create multiple tickets based on parameters
      DO ls_param-quantity TIMES.
        " Clear structure before reuse
        CLEAR: ls_create.

        " Populate the create structure with explicit typing
        ls_create-%cid = |BULK_{ sy-index }_{ sy-tabix }|.
        ls_create-EventId = ls_param-event_id.
        ls_create-CustomerId = ls_param-customer_id.
        ls_create-TicketCount = 1.  " Individual tickets
        ls_create-TicketType = ls_param-ticket_type.

        APPEND ls_create TO lt_create.
      ENDDO.
    ENDLOOP.

    IF lines( lt_create ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
        ENTITY tickets
          CREATE FIELDS ( EventId CustomerId TicketCount TicketType )
          WITH lt_create
        MAPPED DATA(ls_mapped)
        FAILED failed
        REPORTED reported.

      " Read created tickets for result
      IF lines( ls_mapped-tickets ) > 0.
        READ ENTITIES OF zi_tickets IN LOCAL MODE
          ENTITY tickets
            ALL FIELDS WITH CORRESPONDING #( ls_mapped-tickets )
            RESULT DATA(lt_result).
      ENDIF.
    ENDIF.

  ENDMETHOD.

  METHOD CancelTicket.
    " Cancelled tickets
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-IsUsed = abap_true.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Cannot cancel used ticket' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).
      ls_update-TicketStatus = gc_ticket_status-cancelled.
      APPEND ls_update TO lt_update.

    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
       UPDATE FIELDS ( TicketStatus )
       WITH lt_update
       FAILED failed
       REPORTED reported.

      result = CORRESPONDING #( lt_update ).
    ENDIF.
  ENDMETHOD.

  METHOD create_tickets.
    " Read the action parameters
    READ TABLE keys INTO DATA(ls_key) INDEX 1.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    DATA(ls_param) = ls_key-%param.

    TRY.
        " Create a new ticket entity
        DATA: lt_create TYPE TABLE FOR CREATE zi_tickets.

        " Build ticket data from parameters - declare with explicit type first
        DATA: ls_create TYPE STRUCTURE FOR CREATE zi_tickets.

        ls_create = VALUE #( %cid = 'TICKET_CREATED'
                             EventId = ls_param-event_id
                             CustomerId = ls_param-customer_id
                             TicketCode = ls_param-ticket_code
                             PurchaseDate = ls_param-purchase_date ).

        APPEND ls_create TO lt_create.

        " Create the ticket - fix entity name consistency
        MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
          ENTITY tickets
            CREATE FIELDS ( EventId CustomerId TicketCode PurchaseDate )
            WITH lt_create
            MAPPED DATA(ls_mapped)
            FAILED failed
            REPORTED reported.

        " Read the created ticket for results
        IF lines( ls_mapped-tickets ) > 0.
          READ ENTITIES OF zi_tickets IN LOCAL MODE
            ENTITY tickets
              ALL FIELDS WITH CORRESPONDING #( ls_mapped-tickets )
              RESULT DATA(lt_result).

          " If you need to return the result, assign it to the method's result parameter
          " result = lt_result.
        ENDIF.

      CATCH cx_root INTO DATA(lx_error).
        APPEND VALUE #( %cid = 'TICKET_CREATED'
                        %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error creating tickets: { lx_error->get_text( ) }| ) ) TO reported-tickets.
    ENDTRY.
  ENDMETHOD.

  METHOD generate_qr_code.
    " Regenerate QR code for existing tickets
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_ticket).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_ticket INTO DATA(ls_ticket).
      TRY.
          DATA ls_update LIKE LINE OF lt_update.
          ls_update = CORRESPONDING #( ls_ticket ).

          ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = ls_ticket-QrCode ).
          APPEND ls_update TO lt_update.

        CATCH cx_root INTO DATA(lx_error).
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error generating QR code: { lx_error->get_text(  ) } | ) ) TO reported-tickets.
      ENDTRY.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
       UPDATE FIELDS ( Qrcode )
       WITH lt_update
       FAILED failed
       REPORTED reported.

      result = CORRESPONDING #( lt_update ).

    ENDIF.
  ENDMETHOD.

  METHOD generate_ticket_code.
    " Regenerate ticket code for existing tickets
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      TRY.
          DATA ls_update LIKE LINE OF lt_update.
          ls_update = CORRESPONDING #( ls_ticket ).

          ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).
          APPEND ls_update TO lt_update.

        CATCH cx_root INTO DATA(lx_error).
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error generating ticket code: { lx_error->get_text(  ) } | ) ) TO reported-tickets.
      ENDTRY.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
        UPDATE FIELDS ( ticketCode )
        WITH lt_update
        FAILED failed
        REPORTED reported.


      " Return updated tickets
      result = CORRESPONDING #( lt_update ).

    ENDIF.

  ENDMETHOD.

  METHOD NavigateToEvent.
  ENDMETHOD.

  METHOD regenerate_codes.
    " Regenerate both ticket code and QR code
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      TRY.
          DATA ls_update LIKE LINE OF lt_update.
          ls_update = CORRESPONDING #( ls_ticket ).

          ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).
          ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = ls_ticket-TicketCode ).
          APPEND ls_update TO lt_update.

        CATCH cx_root INTO DATA(lx_error).
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error regenerating codes: { lx_error->get_text(  ) } | ) ) TO reported-tickets.
      ENDTRY.

      IF lines( lt_update ) > 0.
        MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
         ENTITY tickets
         UPDATE FIELDS ( TicketCode QrCode )
         WITH lt_update
         FAILED failed
         REPORTED reported.

        result = CORRESPONDING #( lt_update ).

      ENDIF.
    ENDLOOP.

  ENDMETHOD.

  METHOD ValidateTicket.
    " Mark ticket as used and set validation details
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      IF ls_ticket-IsUsed = abap_true.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text =  'Ticket is already used' ) ) TO reported-tickets.
      ENDIF.

      IF ls_ticket-TicketStatus = gc_ticket_status-cancelled.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot validate cancelled ticket' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).
      ls_update-IsUsed = abap_true.
      ls_update-TicketStatus = gc_ticket_status-used.
      ls_update-ValidationDate = cl_abap_context_info=>get_system_date(  ).
      ls_update-UsedDate = cl_abap_context_info=>get_system_date(  ).
      ls_update-UsedTime = cl_abap_context_info=>get_system_time(  ).

      APPEND ls_update TO lt_update.

    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
       UPDATE FIELDS ( IsUsed TicketStatus ValidationDate UsedDate UsedTime )
       WITH lt_update
       FAILED failed
       REPORTED reported.

      result = CORRESPONDING #( lt_update ).
    ENDIF.
  ENDMETHOD.

  METHOD enrich_event_data.
    " Read tickets with Event ID
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     FIELDS ( EventId ) WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    IF lines( lt_tickets ) = 0.
      RETURN.
    ENDIF.

    DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket) WHERE EventId IS NOT INITIAL.
      " Get event details from event master data
      SELECT SINGLE event_name, event_date, location
      FROM zevents
      WHERE EventId = @ls_ticket-EventId
      INTO @DATA(ls_event).

      IF sy-subrc = 0.
        DATA ls_update LIKE LINE OF lt_update.
        ls_update = CORRESPONDING #( ls_ticket ).
        ls_update-EventName = ls_event-event_name.
        ls_update-EventDate = ls_event-event_date.
        ls_update-EventLocation = ls_event-location.
        APPEND ls_update TO lt_update.
      ENDIF.
    ENDLOOP.

    "Update with enriched event data
    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( EventName EventDate EventLocation )
       WITH lt_update.
    ENDIF.

  ENDMETHOD.

  METHOD generate_unique_keys.
    " Read entities that need key generation
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets)
     FAILED DATA(failed_results).

    IF lines( lt_tickets ) = 0.
      RETURN.
    ENDIF.

    " Separate update tables for different field combinations
    DATA: lt_update_both      TYPE TABLE FOR UPDATE zi_tickets,
          lt_update_code_only TYPE TABLE FOR UPDATE zi_tickets,
          lt_update_qr_only   TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      " Check what needs to be generated
      DATA: lv_need_ticket_code TYPE abap_bool VALUE abap_false,
            lv_need_qr_code     TYPE abap_bool VALUE abap_false.

      IF ls_ticket-TicketCode IS INITIAL.
        lv_need_ticket_code = abap_true.
      ENDIF.

      IF ls_ticket-QrCode IS INITIAL.
        lv_need_qr_code = abap_true.
      ENDIF.

      " Skip if nothing needs to be generated
      IF lv_need_ticket_code = abap_false AND lv_need_qr_code = abap_false.
        CONTINUE.
      ENDIF.

      TRY.
          DATA ls_update LIKE LINE OF lt_update_both.
          ls_update = CORRESPONDING #( ls_ticket ).

          " Generate ticket code if needed
          IF lv_need_ticket_code = abap_true.
            ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).
          ENDIF.

          " Generate QR code if needed
          IF lv_need_qr_code = abap_true.
            DATA(lv_code_for_qr) = COND #( WHEN lv_need_ticket_code = abap_true
                                           THEN ls_update-TicketCode
                                           ELSE ls_ticket-TicketCode ).

            IF lv_code_for_qr IS NOT INITIAL.
              ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = lv_code_for_qr ).
            ELSE.
              lv_need_qr_code = abap_false. " Can't generate QR without ticket code
            ENDIF.
          ENDIF.

          " Add to appropriate update table based on what's being updated
          IF lv_need_ticket_code = abap_true AND lv_need_qr_code = abap_true.
            APPEND ls_update TO lt_update_both.
          ELSEIF lv_need_ticket_code = abap_true.
            APPEND ls_update TO lt_update_code_only.
          ELSEIF lv_need_qr_code = abap_true.
            APPEND ls_update TO lt_update_qr_only.
          ENDIF.

        CATCH cx_uuid_error cx_http_dest_provider_error INTO DATA(lx_uuid).
          APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed_results-tickets.
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error generating unique keys: { lx_uuid->get_text( ) }| ) ) TO reported-tickets.

        CATCH cx_sy_conversion_error INTO DATA(lx_conv).
          APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed_results-tickets.
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Conversion error in key generation: { lx_conv->get_text( ) }| ) ) TO reported-tickets.
      ENDTRY.

      " Clear flags for next iteration
      CLEAR: lv_need_ticket_code, lv_need_qr_code.
    ENDLOOP.

    " Perform updates with specific field lists
    IF lines( lt_update_both ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( TicketCode QrCode )
       WITH lt_update_both
       FAILED failed_results.
    ENDIF.

    IF lines( lt_update_code_only ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( TicketCode )
       WITH lt_update_code_only
       FAILED failed_results.
    ENDIF.

    IF lines( lt_update_qr_only ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( QrCode )
       WITH lt_update_qr_only
       FAILED failed_results.
    ENDIF.

  ENDMETHOD.

  METHOD set_initial_values.
    " Read entities that need initialization
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets)
     FAILED DATA(ls_failed).

    IF lines( lt_tickets ) = 0.
      RETURN.
    ENDIF.

    " Set initial values for the tickets
    DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).

      " Flag to track if any field was updated
      DATA(lv_has_updates) = abap_false.

      " Set default values if empty
      IF ls_ticket-TicketStatus IS INITIAL.
        ls_update-TicketStatus = gc_ticket_status-active.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-TicketCount IS INITIAL.
        ls_update-TicketCount = 1.  " Fixed: was incorrectly ls_ticket-TicketCode
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-TicketType IS INITIAL.
        ls_update-TicketType = gc_ticket_type-standard.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-PurchaseDate IS INITIAL.
        ls_update-PurchaseDate = cl_abap_context_info=>get_system_date( ).
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-IsUsed IS INITIAL.
        ls_update-IsUsed = abap_false.
        lv_has_updates = abap_true.
      ENDIF.

      " Only add to update table if there are actual changes
      IF lv_has_updates = abap_true.
        APPEND ls_update TO lt_update.
      ENDIF.
    ENDLOOP.

    " Update entities with values ONLY if there are records to update
    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
        UPDATE FIELDS ( TicketStatus TicketCount TicketType IsUsed PurchaseDate )
        WITH lt_update
        FAILED ls_failed.
    ENDIF.

  ENDMETHOD.

  METHOD update_attendees.

    TYPES: BEGIN OF ty_event_summary,
             EventId     TYPE z_event_id,
             TicketCount TYPE z_ticket_count,
           END OF ty_event_summary.

    " This method can be used to update the attendee count
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     FIELDS ( EventId TicketCount ) WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    " Group by event id and sum the ticket count
    DATA: lt_event_summary TYPE SORTED TABLE OF ty_event_summary WITH UNIQUE KEY EventId.

    LOOP AT lt_tickets INTO DATA(ls_ticket) WHERE EventId IS NOT INITIAL.
      COLLECT VALUE ty_event_summary(
           EventId = ls_ticket-EventId
           TicketCount = ls_ticket-TicketCount ) INTO lt_event_summary.
    ENDLOOP.

    " Update event attendee counts (if you have such a field in events table)
    "LOOP AT lt_event_summary INTO ls_ticket.
    " You can implement logic to update event attendee count here
    " This is just a placeholder for business logic
    "ENDLOOP.

  ENDMETHOD.

  METHOD set_timestamps.

    " Set creation and modification timestamp
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).
      DATA(lv_now) = cl_abap_context_info=>get_system_date(  ).
      DATA(lv_user) = cl_abap_context_info=>get_user_technical_name(  ).

      IF ls_ticket-CreatedAt IS INITIAL.
        ls_update-CreatedAt = lv_now.
        ls_update-CreatedBy = lv_user.
      ENDIF.

      ls_update-LastChangedAt = lv_now.
      ls_update-LastChangedBy = lv_user.

      APPEND ls_update TO lt_update.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
        UPDATE FIELDS ( CreatedAt CreatedBy LastChangedAt lastChangedBy )
        WITH lt_update.
    ENDIF.

  ENDMETHOD.

  METHOD validate_business_rules.
    " Read tickets for business rules validation
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
      ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      " business rule: Can't purchase tickets for past event
      IF ls_ticket-EventDate < cl_abap_context_info=>get_system_date(  ).
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'cannot purchase tickets for past events' ) ) TO reported-tickets.
      ENDIF.

      " Business rule: used tickets cannot be modified ( except cancel )
      IF ls_ticket-IsUsed = abap_true AND ls_ticket-TicketStatus <> gc_ticket_status-used.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Used tickets cannot be modified' ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.

  METHOD validate_customer_exists.
    " Read tickets to validate
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
      FIELDS ( CustomerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-CustomerId IS INITIAL OR ls_ticket-CustomerId = '000000'.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = ' valid customer Id required ' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      " Check if customer exists ( adjust table name as needed )
      SELECT SINGLE @abap_true
       FROM zcustomer_faces
       WHERE customer_id = @ls_ticket-CustomerId
       INTO @DATA(lv_exists).


      IF lv_exists <> abap_true.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Customer { ls_ticket-CustomerId } does not exist | ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_event_exists.

    " Read tickets to validate
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
      FIELDS ( EventId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-EventId IS INITIAL.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event id is mandatory' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      " Check if event exist
      SELECT SINGLE @abap_true
       FROM zevents
       WHERE EventId = @ls_ticket-EventId
       INTO @DATA(lv_exists).

      IF lv_exists <> abap_true.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Event: { ls_ticket-EventId } does not exist | ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_ticket_data.

    " Read tickets to validate
    READ ENTITIES OF zi_tickets IN LOCAL MODE
      ENTITY Tickets
      FIELDS ( CustomerId TicketCount TicketStatus ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets)
      FAILED DATA(failed_tickets)
      REPORTED DATA(reported_tickets).

    LOOP AT lt_tickets INTO DATA(ls_tickets).
      " Validate Customer ID is not initial
      IF ls_tickets-CustomerId IS INITIAL.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed_tickets-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Customer ID cannot be empty' ) ) TO reported_tickets-tickets.

      ENDIF.

      " Validate ticket count (should be greater than 0)
      IF ls_tickets-TicketCount IS INITIAL OR ls_tickets-TicketCount <= 0.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed_tickets-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Ticket count must be greater than 0' ) ) TO reported_tickets-tickets.

      ENDIF.

      " Validate ticket count limit (Business rules: Max 10 tickets per purchase)
      IF ls_tickets-TicketCount > 10.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed_tickets-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Maximum 10 tickets allowed per purchase' ) ) TO reported_tickets-tickets.
      ENDIF.

      " Validate ticket status
      DATA(lt_valid_status) = VALUE string_table( ( gc_ticket_status-active )
                                                   ( gc_ticket_status-cancelled )
                                                   ( gc_ticket_status-used )
                                                   ( gc_ticket_status-expired ) ).

      IF NOT line_exists( lt_valid_status[ table_line = ls_tickets-TicketStatus ] ).
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed_tickets-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Invalid ticket status: { ls_tickets-TicketStatus }| ) ) TO reported_tickets-tickets.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.

  METHOD validate_unique_combination.
    " Read tickets for uniqueness check
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      " Skip if key fields are empty ( Will be caught by other validations )
      IF ls_ticket-EventId IS INITIAL.
        CONTINUE.
      ENDIF.

      " Check for existing tickets with same combination in persistent table
      SELECT COUNT( * )
      FROM ztickets
      WHERE event_id = @ls_ticket-EventId
        AND customer_id = @ls_ticket-CustomerId
        AND ticket_code = @ls_ticket-TicketCode
        AND ticket_status = @ls_ticket-TicketStatus
        INTO @DATA(lv_count).

      IF lv_count > 0.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = | Duplicate ticket: Customer { ls_ticket-CustomerId } already has an active ticket for Event { ls_ticket-EventId } | ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD generate_ticket_code_internal.
    " Create system UUID object
    DATA(lo_uuid) = cl_uuid_factory=>create_system_uuid(  ).

    " Generate a 32-character hexadecimal UUID
    DATA(lv_uuid) = lo_uuid->create_uuid_c32(  ).

    " Build ticket code: EventId + dash + first character of UUID
    rv_ticket_code = |{ iv_event_id }-{ lv_uuid(12) }|.

  ENDMETHOD.

  METHOD generate_qr_code_internal.

    DATA lv_url TYPE string.
    DATA client TYPE REF TO if_web_http_client.
    DATA lv_ticket_code_encoder TYPE string.
    DATA lv_qr_code_xstring TYPE string.

    " Convert fixed-length char to string first
    DATA(lv_ticket_code_str) = CONV string( iv_ticket_code ).

    " URL encode the ticket code to safely embed in URL
    lv_ticket_code_encoder = cl_abap_dyn_prg=>escape_xss_url( lv_ticket_code_str ).

    " Construct QR code generation URL (150x150 PNG)
    lv_url = |http://api.qrserver.com/v1/create-qr-code/?size=150x150&data={ lv_ticket_code_encoder }|.

    DATA(lo_destination) = cl_http_destination_provider=>create_by_url( lv_url ).

    TRY.
        client = cl_web_http_client_manager=>create_by_http_destination( lo_destination ).
      CATCH cx_root INTO DATA(lx_error).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
