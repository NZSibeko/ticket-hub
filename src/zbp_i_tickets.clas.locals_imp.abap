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

    METHODS set_initial_values FOR DETERMINE ON SAVE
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
      RAISING   cx_uuid_error.

    METHODS generate_qr_code_internal
      IMPORTING
                VALUE(iv_ticket_code) TYPE zi_qr_code
      RETURNING VALUE(rv_qr_code)     TYPE xstring
      RAISING   cx_uuid_error cx_http_dest_provider_error.

    " Helper method to check if EventId is valid
    METHODS is_valid_event_id
      IMPORTING
        iv_event_id     TYPE zi_tickets-EventId
      RETURNING
        VALUE(rv_valid) TYPE abap_bool.

    " Helper method to get proper current timestamp
    METHODS get_current_timestamp
      RETURNING VALUE(rv_timestamp) TYPE timestampl.

    " Helper method to validate date values
    METHODS is_valid_date
      IMPORTING
        iv_date         TYPE dats
      RETURNING
        VALUE(rv_valid) TYPE abap_bool.

    " Helper method to get a safe date value
    METHODS get_safe_date
      IMPORTING
        iv_date         TYPE dats OPTIONAL
      RETURNING
        VALUE(rv_date)  TYPE dats.

ENDCLASS.

CLASS lhc_Tickets IMPLEMENTATION.

  METHOD get_current_timestamp.
    " Get current timestamp properly
    GET TIME STAMP FIELD rv_timestamp.
  ENDMETHOD.

  METHOD is_valid_date.
    " Handle both internal (YYYYMMDD) and external (YYYY-MM-DD) formats
    IF iv_date IS INITIAL OR
       iv_date = '00000000' OR
       iv_date = '0000-00-00' OR
       iv_date = ''.
      rv_valid = abap_false.
      RETURN.
    ENDIF.

    " Convert to string for validation
    DATA(lv_date_str) = CONV string( iv_date ).

    " Remove any dashes for internal format validation
    REPLACE ALL OCCURRENCES OF '-' IN lv_date_str WITH ''.

    " Check if it's in YYYYMMDD format (8 characters)
    IF strlen( lv_date_str ) <> 8.
      rv_valid = abap_false.
      RETURN.
    ENDIF.

    " Use more robust date validation without conversion errors
    TRY.
        " Extract year, month, and day components as strings first
        DATA(lv_year_str) = lv_date_str(4).
        DATA(lv_month_str) = lv_date_str+4(2).
        DATA(lv_day_str) = lv_date_str+6(2).

        " Check if all components are numeric
        IF lv_year_str CN '0123456789' OR
           lv_month_str CN '0123456789' OR
           lv_day_str CN '0123456789'.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        " Convert to numbers only after validating they are numeric
        DATA(lv_year) = CONV i( lv_year_str ).
        DATA(lv_month) = CONV i( lv_month_str ).
        DATA(lv_day) = CONV i( lv_day_str ).

        " Basic validation of date components
        IF lv_year < 1900 OR lv_year > 9999 OR
           lv_month < 1 OR lv_month > 12 OR
           lv_day < 1 OR lv_day > 31.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        " Additional validation for specific months
        IF ( lv_month = 4 OR lv_month = 6 OR lv_month = 9 OR lv_month = 11 ) AND lv_day > 30.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        " February validation (considering leap years)
        IF lv_month = 2.
          " Check for leap year
          IF ( lv_year MOD 4 = 0 AND lv_year MOD 100 <> 0 ) OR ( lv_year MOD 400 = 0 ).
            IF lv_day > 29.
              rv_valid = abap_false.
              RETURN.
            ENDIF.
          ELSE.
            IF lv_day > 28.
              rv_valid = abap_false.
              RETURN.
            ENDIF.
          ENDIF.
        ENDIF.

        rv_valid = abap_true.
      CATCH cx_root.
        rv_valid = abap_false.
    ENDTRY.
  ENDMETHOD.

  METHOD get_safe_date.
    " Always return current date as safe default
    rv_date = cl_abap_context_info=>get_system_date( ).
  ENDMETHOD.

  METHOD is_valid_event_id.
    " Check if EventId is not initial and not zero-filled
    IF iv_event_id IS NOT INITIAL.
      " Convert raw to string to check for zero-filled values
      DATA(lv_hex_string) = |{ iv_event_id }|.
      " Check if it's not all zeros (32 characters of '0' for a 16-byte raw field)
      IF lv_hex_string <> '00000000000000000000000000000000'.
        rv_valid = abap_true.
      ELSE.
        rv_valid = abap_false.
      ENDIF.
    ELSE.
      rv_valid = abap_false.
    ENDIF.
  ENDMETHOD.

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

      " Validate required parameters
      IF NOT me->is_valid_event_id( ls_param-event_id ).
        APPEND VALUE #( %cid = |BULK_ERROR_{ sy-tabix }|
                        %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Valid Event ID is required for bulk creation' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      " Create multiple tickets based on parameters
      DO ls_param-quantity TIMES.
        " Clear structure before reuse
        CLEAR: ls_create.

        " Populate the create structure with explicit typing
        ls_create-%cid = |BULK_{ sy-index }_{ sy-tabix }|.
        ls_create-EventId = ls_param-event_id.
        ls_create-CustomerId = ls_param-customer_id.
        ls_create-TicketCount = 1.  " Individual tickets
        ls_create-TicketType = gc_ticket_type-standard.

        " FIX: Use safe date method to ensure valid date
        ls_create-PurchaseDate = me->get_safe_date( ).

        ls_create-TicketStatus = gc_ticket_status-active.

        APPEND ls_create TO lt_create.
      ENDDO.
    ENDLOOP.

    IF lines( lt_create ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
        ENTITY tickets
          CREATE FIELDS ( EventId CustomerId TicketCount TicketType PurchaseDate TicketStatus )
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

    " Validate EventId before proceeding
    IF NOT me->is_valid_event_id( ls_param-event_id ).
      APPEND VALUE #( %cid = 'TICKET_CREATED'
                      %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Valid Event ID is required' ) ) TO reported-tickets.
      RETURN.
    ENDIF.

    TRY.
        " Create a new ticket entity
        DATA: lt_create TYPE TABLE FOR CREATE zi_tickets.

        " Build ticket data from parameters - declare with explicit type first
        DATA: ls_create TYPE STRUCTURE FOR CREATE zi_tickets.

        " FIX: Use safe date method
        DATA(lv_purchase_date) = me->get_safe_date( ).

        ls_create = VALUE #( %cid = 'TICKET_CREATED'
                             EventId = ls_param-event_id
                             CustomerId = ls_param-customer_id
                             TicketCode = ls_param-ticket_code
                             PurchaseDate = lv_purchase_date
                             TicketCount = 1
                             TicketStatus = gc_ticket_status-active
                             TicketType = gc_ticket_type-standard ).

        APPEND ls_create TO lt_create.

        " Create the ticket
        MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
          ENTITY tickets
            CREATE FIELDS ( EventId CustomerId TicketCode PurchaseDate TicketCount TicketStatus TicketType )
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

          " Return the result if method signature requires it
          IF result IS REQUESTED.
            result = CORRESPONDING #( lt_result ).
          ENDIF.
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

          " Ensure we have a ticket code before generating QR
          IF ls_ticket-TicketCode IS INITIAL.
            ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).
          ENDIF.

          ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = ls_ticket-TicketCode ).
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
       UPDATE FIELDS ( QrCode TicketCode )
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
      " Validate EventId before generating code
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot generate ticket code without valid Event ID' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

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
        UPDATE FIELDS ( TicketCode )
        WITH lt_update
        FAILED failed
        REPORTED reported.

      " Return updated tickets
      result = CORRESpONDING #( lt_update ).

    ENDIF.

  ENDMETHOD.

  METHOD NavigateToEvent.
  ENDMETHOD.

  METHOD regenerate_codes.

    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      " Check if EventId is valid using helper method
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot regenerate codes without valid Event ID' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      TRY.
          DATA ls_update LIKE LINE OF lt_update.
          ls_update = CORRESPONDING #( ls_ticket ).

          " Generate new ticket code first
          ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).

          " Use the NEW ticket code for QR generation, not the old one
          ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = ls_update-TicketCode ).

          APPEND ls_update TO lt_update.

        CATCH cx_root INTO DATA(lx_error).
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error regenerating codes: { lx_error->get_text( ) }| ) ) TO reported-tickets.
      ENDTRY.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
       UPDATE FIELDS ( TicketCode QrCode )
       WITH lt_update
       FAILED failed
       REPORTED reported.

      result = CORRESPONDING #( lt_update ).
    ENDIF.
  ENDMETHOD.

  METHOD ValidateTicket.
    " Mark ticket as used and set validation details
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.
    DATA(lv_current_time) = cl_abap_context_info=>get_system_time( ).

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      IF ls_ticket-IsUsed = abap_true.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text =  'Ticket is already used' ) ) TO reported-tickets.
        CONTINUE.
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

      " FIX: Use safe date method to ensure valid dates
      DATA(lv_safe_date) = me->get_safe_date( ).
      ls_update-ValidationDate = lv_safe_date.
      ls_update-UsedDate = lv_safe_date.

      ls_update-UsedTime = lv_current_time.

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

      " Only process valid EventIds
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        CONTINUE.
      ENDIF.

      " Get event details - use actual database field names
      SELECT SINGLE event_name, event_date, location
      FROM zevents
      WHERE eventid = @ls_ticket-EventId
      INTO @DATA(ls_event).

      IF sy-subrc = 0.
        DATA ls_update LIKE LINE OF lt_update.
        ls_update = CORRESPONDING #( ls_ticket ).
        ls_update-EventName = ls_event-event_name.

        " FIX: Use safe date method for event date
        IF me->is_valid_date( ls_event-event_date ).
          ls_update-EventDate = ls_event-event_date.
        ELSE.
          " Use safe date if event date is invalid
          ls_update-EventDate = me->get_safe_date( ).
        ENDIF.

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

    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update_both      TYPE TABLE FOR UPDATE zi_tickets,
          lt_update_code_only TYPE TABLE FOR UPDATE zi_tickets,
          lt_update_qr_only   TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).

      " CRITICAL: Check if EventId is valid before proceeding
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot generate codes without valid Event ID' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      DATA: lv_need_ticket_code TYPE abap_bool VALUE abap_false,
            lv_need_qr_code     TYPE abap_bool VALUE abap_false.

      IF ls_ticket-TicketCode IS INITIAL.
        lv_need_ticket_code = abap_true.
      ENDIF.

      IF ls_ticket-QrCode IS INITIAL.
        lv_need_qr_code = abap_true.
      ENDIF.

      IF lv_need_ticket_code = abap_false AND lv_need_qr_code = abap_false.
        CONTINUE.
      ENDIF.

      TRY.
          DATA ls_update LIKE LINE OF lt_update_both.
          ls_update = CORRESPONDING #( ls_ticket ).

          " Generate ticket code if needed - with valid EventId
          IF lv_need_ticket_code = abap_true.
            ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).
          ENDIF.

          " Generate QR code if needed
          IF lv_need_qr_code = abap_true.
            " Fix: Convert to proper type for QR code generation
            DATA(lv_code_for_qr) = COND zi_qr_code( WHEN lv_need_ticket_code = abap_true
                                                    THEN CONV zi_qr_code( ls_update-TicketCode )
                                                    ELSE ls_ticket-TicketCode ).

            " Ensure we have a valid ticket code before generating QR
            IF lv_code_for_qr IS NOT INITIAL.
              ls_update-QrCode = me->generate_qr_code_internal( iv_ticket_code = lv_code_for_qr ).
            ELSE.
              lv_need_qr_code = abap_false.
            ENDIF.
          ENDIF.

          " Add to appropriate update table
          IF lv_need_ticket_code = abap_true AND lv_need_qr_code = abap_true.
            APPEND ls_update TO lt_update_both.
          ELSEIF lv_need_ticket_code = abap_true.
            APPEND ls_update TO lt_update_code_only.
          ELSEIF lv_need_qr_code = abap_true.
            APPEND ls_update TO lt_update_qr_only.
          ENDIF.

        CATCH cx_uuid_error cx_http_dest_provider_error INTO DATA(lx_error).
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error generating unique keys: { lx_error->get_text( ) }| ) ) TO reported-tickets.
      ENDTRY.

      CLEAR: lv_need_ticket_code, lv_need_qr_code.
    ENDLOOP.

    " Update entities with both fields
    IF lines( lt_update_both ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( TicketCode QrCode )
       WITH lt_update_both.
    ENDIF.

    " Update entities with ticket code only
    IF lines( lt_update_code_only ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( TicketCode )
       WITH lt_update_code_only.
    ENDIF.

    " Update entities with QR code only
    IF lines( lt_update_qr_only ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( QrCode )
       WITH lt_update_qr_only.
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

    " FIX: Use the proper timestamp method
    DATA(lv_current_timestamp) = me->get_current_timestamp( ).
    DATA(lv_current_user) = cl_abap_context_info=>get_user_technical_name( ).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).

      " Flag to track if any field was updated
      DATA(lv_has_updates) = abap_false.

      " Set default values if empty - ensuring NOT NULL constraints are met
      IF ls_ticket-TicketStatus IS INITIAL.
        ls_update-TicketStatus = gc_ticket_status-active.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-TicketCount IS INITIAL OR ls_ticket-TicketCount = 0.
        ls_update-TicketCount = 1.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-TicketType IS INITIAL.
        ls_update-TicketType = gc_ticket_type-standard.
        lv_has_updates = abap_true.
      ENDIF.

      " FIX: Use safe date method for PurchaseDate - CRITICAL FIX FOR NULL CONSTRAINT
      IF ls_ticket-PurchaseDate IS INITIAL OR
         ls_ticket-PurchaseDate = '00000000' OR
         NOT me->is_valid_date( ls_ticket-PurchaseDate ).
        ls_update-PurchaseDate = me->get_safe_date( ).
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-IsUsed IS INITIAL.
        ls_update-IsUsed = abap_false.
        lv_has_updates = abap_true.
      ENDIF.

      " FIX: Proper timestamp handling - check for initial or zero values
      IF ls_ticket-CreatedAt IS INITIAL OR ls_ticket-CreatedAt = 0.
        ls_update-CreatedAt = lv_current_timestamp.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-CreatedBy IS INITIAL.
        ls_update-CreatedBy = lv_current_user.
        lv_has_updates = abap_true.
      ENDIF.

      " Always update LastChanged fields for any modification
      ls_update-LastChangedAt = lv_current_timestamp.
      ls_update-LastChangedBy = lv_current_user.
      lv_has_updates = abap_true.

      " Set default values for draft fields
      IF ls_ticket-EventName IS INITIAL.
        ls_update-EventName = 'Draft Event'.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-CustomerName IS INITIAL.
        ls_update-CustomerName = 'Draft Customer'.
        lv_has_updates = abap_true.
      ENDIF.

      " Handle mandatory key fields
      READ TABLE keys INTO DATA(ls_key) INDEX sy-tabix.

      " EventId handling - must not be initial for NOT NULL constraint
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        IF sy-subrc = 0 AND me->is_valid_event_id( ls_key-EventId ).
          ls_update-EventId = ls_key-EventId.
          lv_has_updates = abap_true.
        ELSE.
          " Cannot proceed without valid EventId for NOT NULL field
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Valid Event ID is mandatory' ) ) TO reported-tickets.
          CONTINUE.
        ENDIF.
      ENDIF.

      " CustomerId handling - must not be initial for NOT NULL constraint
      IF ls_ticket-CustomerId IS INITIAL.
        IF sy-subrc = 0 AND ls_key-CustomerId IS NOT INITIAL.
          ls_update-CustomerId = ls_key-CustomerId.
          lv_has_updates = abap_true.
        ELSE.
          " Cannot proceed without valid CustomerId for NOT NULL field
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Customer ID is mandatory' ) ) TO reported-tickets.
          CONTINUE.
        ENDIF.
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
        UPDATE FIELDS ( TicketStatus TicketCount TicketType IsUsed PurchaseDate EventId CustomerId CreatedAt CreatedBy LastChangedAt LastChangedBy EventName CustomerName )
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
      " Only process valid EventIds
      IF me->is_valid_event_id( ls_ticket-EventId ).
        COLLECT VALUE ty_event_summary(
             EventId = ls_ticket-EventId
             TicketCount = ls_ticket-TicketCount ) INTO lt_event_summary.
      ENDIF.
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

    " FIX: Use proper timestamp method
    DATA(lv_current_timestamp) = me->get_current_timestamp( ).
    DATA(lv_current_user) = cl_abap_context_info=>get_user_technical_name( ).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).

      DATA(lv_needs_update) = abap_false.

      " FIX: Only set CreatedAt/CreatedBy if they are truly initial or zero
      IF ls_ticket-CreatedAt IS INITIAL OR ls_ticket-CreatedAt = 0.
        ls_update-CreatedAt = lv_current_timestamp.
        ls_update-CreatedBy = lv_current_user.
        lv_needs_update = abap_true.
      ENDIF.

      " Always update LastChanged fields for any save operation
      ls_update-LastChangedAt = lv_current_timestamp.
      ls_update-LastChangedBy = lv_current_user.
      lv_needs_update = abap_true.

      IF lv_needs_update = abap_true.
        APPEND ls_update TO lt_update.
      ENDIF.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
        UPDATE FIELDS ( CreatedAt CreatedBy LastChangedAt LastChangedBy )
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
      " FIX: Validate EventDate before comparison
      IF me->is_valid_date( ls_ticket-EventDate ) AND
         ls_ticket-EventDate < cl_abap_context_info=>get_system_date( ).
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot purchase tickets for past events' ) ) TO reported-tickets.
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
                        text = 'Valid customer ID required' ) ) TO reported-tickets.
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
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event ID is mandatory' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      " Check if event exist
      SELECT SINGLE @abap_true
       FROM zevents
       WHERE eventId = @ls_ticket-EventId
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
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_tickets).
      " Validate Customer ID is not initial
      IF ls_tickets-CustomerId IS INITIAL.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Customer ID cannot be empty' ) ) TO reported-tickets.

      ENDIF.

      " Validate ticket count (should be greater than 0)
      IF ls_tickets-TicketCount IS INITIAL OR ls_tickets-TicketCount <= 0.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Ticket count must be greater than 0' ) ) TO reported-tickets.

      ENDIF.

      " Validate ticket count limit (Business rules: Max 10 tickets per purchase)
      IF ls_tickets-TicketCount > 10.
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Maximum 10 tickets allowed per purchase' ) ) TO reported-tickets.
      ENDIF.

      " Validate ticket status
      DATA(lt_valid_status) = VALUE string_table( ( gc_ticket_status-active )
                                                   ( gc_ticket_status-cancelled )
                                                   ( gc_ticket_status-used )
                                                   ( gc_ticket_status-expired ) ).

      IF NOT line_exists( lt_valid_status[ table_line = ls_tickets-TicketStatus ] ).
        APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_tickets-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Invalid ticket status: { ls_tickets-TicketStatus }| ) ) TO reported-tickets.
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
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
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
                        text = |Duplicate ticket: Customer { ls_ticket-CustomerId } already has an active ticket for Event { ls_ticket-EventId } | ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD generate_ticket_code_internal.
    " Check if event_id is valid before using it
    IF NOT me->is_valid_event_id( iv_event_id ).
      " Raise an exception or handle the error
      RAISE EXCEPTION TYPE cx_uuid_error
        EXPORTING
          textid = cx_uuid_error=>cx_uuid_error.
    ENDIF.

    DATA(lo_uuid) = cl_uuid_factory=>create_system_uuid( ).
    DATA(lv_uuid) = lo_uuid->create_uuid_c32( ).

    " Convert raw EventId to hex string for concatenation
    DATA(lv_event_hex) = |{ iv_event_id }|.

    " Use first 8 characters of event hex and first 12 of UUID
    rv_ticket_code = |{ lv_event_hex(8) }-{ lv_uuid(12) }|.
  ENDMETHOD.

  METHOD generate_qr_code_internal.

    DATA lv_url TYPE string.
    DATA client TYPE REF TO if_web_http_client.
    DATA lv_ticket_code_encoder TYPE string.
    DATA lv_qr_code_xstring TYPE string.

    " Ensure we have a valid ticket code
    IF iv_ticket_code IS INITIAL.
      " Use a more specific exception instead of the abstract CX_SY_CONVERSION_ERROR
      RAISE EXCEPTION TYPE cx_uuid_error
        EXPORTING
          textid = cx_uuid_error=>cx_uuid_error.
    ENDIF.

    " Convert fixed-length char to string first
    DATA(lv_ticket_code_str) = CONV string( iv_ticket_code ).

    " Add uniqueness with GUID and timestamp
    DATA(lv_unique_data) = |{ lv_ticket_code_str }-{ cl_uuid_factory=>create_system_uuid( )->create_uuid_c32( ) }-{ sy-datum }{ sy-uzeit }|.

    " URL encode the ticket code to safely embed in URL
    lv_ticket_code_encoder = cl_web_http_utility=>escape_url( lv_unique_data ).

    " Construct QR code generation URL (150x150 PNG)
    lv_url = |http://api.qrserver.com/v1/create-qr-code/?size=150x150&data={ lv_ticket_code_encoder }|.

    DATA(lo_destination) = cl_http_destination_provider=>create_by_url( lv_url ).

    TRY.
        client = cl_web_http_client_manager=>create_by_http_destination( lo_destination ).

        " Execute request and get response
        DATA(lo_response) = client->execute( if_web_http_client=>get ).
        rv_qr_code = lo_response->get_binary( ).

      CATCH cx_root INTO DATA(lx_error).
        " Return empty xstring on error
        CLEAR rv_qr_code.
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
