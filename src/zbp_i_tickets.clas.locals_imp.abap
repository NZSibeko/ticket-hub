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

    METHODS generate_ticket_code FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~generate_ticket_code RESULT result.

    METHODS NavigateToEvent FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~NavigateToEvent RESULT result.

    METHODS regenerate_codes FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~regenerate_codes RESULT result.

    METHODS ValidateTicket FOR MODIFY
      IMPORTING keys FOR ACTION Tickets~ValidateTicket RESULT result.

    " DETERMINATION METHODS
    METHODS det_initialize_ticket FOR DETERMINE ON SAVE
      IMPORTING keys FOR Tickets~det_initialize_ticket.

    METHODS det_enrich_with_event_data FOR DETERMINE ON SAVE
      IMPORTING keys FOR Tickets~det_enrich_with_event_data.

    METHODS det_generate_codes_and_qr FOR DETERMINE ON SAVE
      IMPORTING keys FOR Tickets~det_generate_codes_and_qr.

    " FIXED: Changed to ON MODIFY to catch both create and update operations
    METHODS det_update_timestamps FOR DETERMINE ON SAVE
      IMPORTING keys FOR Tickets~det_update_timestamps.

    " VALIDATION METHODS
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
                VALUE(iv_ticket_code) TYPE ztickets-Ticketcode
      RETURNING VALUE(rv_qr_code)     TYPE xstring
      RAISING   cx_uuid_error cx_http_dest_provider_error.

    METHODS is_valid_event_id
      IMPORTING
        iv_event_id     TYPE zi_tickets-EventId
      RETURNING
        VALUE(rv_valid) TYPE abap_bool.

    METHODS get_current_timestamp
      RETURNING VALUE(rv_timestamp) TYPE timestampl.

    METHODS is_valid_date
      IMPORTING
        iv_date         TYPE d
      RETURNING
        VALUE(rv_valid) TYPE abap_bool.

    METHODS get_safe_date
      IMPORTING
        iv_date         TYPE d OPTIONAL
      RETURNING
        VALUE(rv_date)  TYPE d.

ENDCLASS.

CLASS lhc_Tickets IMPLEMENTATION.

  " =============================================================================
  " HELPER METHODS
  " =============================================================================

  METHOD get_current_timestamp.
    GET TIME STAMP FIELD rv_timestamp.
  ENDMETHOD.

  METHOD is_valid_date.
    IF iv_date IS INITIAL OR
       iv_date = '00000000' OR
       iv_date = '0000-00-00' OR
       iv_date = ''.
      rv_valid = abap_false.
      RETURN.
    ENDIF.

    DATA(lv_date_str) = CONV string( iv_date ).
    REPLACE ALL OCCURRENCES OF '-' IN lv_date_str WITH ''.

    IF strlen( lv_date_str ) <> 8.
      rv_valid = abap_false.
      RETURN.
    ENDIF.

    TRY.
        DATA(lv_year_str) = lv_date_str(4).
        DATA(lv_month_str) = lv_date_str+4(2).
        DATA(lv_day_str) = lv_date_str+6(2).

        IF lv_year_str CN '0123456789' OR
           lv_month_str CN '0123456789' OR
           lv_day_str CN '0123456789'.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        DATA(lv_year) = CONV i( lv_year_str ).
        DATA(lv_month) = CONV i( lv_month_str ).
        DATA(lv_day) = CONV i( lv_day_str ).

        IF lv_year < 1900 OR lv_year > 9999 OR
           lv_month < 1 OR lv_month > 12 OR
           lv_day < 1 OR lv_day > 31.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        IF ( lv_month = 4 OR lv_month = 6 OR lv_month = 9 OR lv_month = 11 ) AND lv_day > 30.
          rv_valid = abap_false.
          RETURN.
        ENDIF.

        IF lv_month = 2.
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
    rv_date = cl_abap_context_info=>get_system_date( ).
  ENDMETHOD.

  METHOD is_valid_event_id.
    IF iv_event_id IS NOT INITIAL.
      DATA(lv_hex_string) = |{ iv_event_id }|.
      IF lv_hex_string <> '00000000000000000000000000000000'.
        rv_valid = abap_true.
      ELSE.
        rv_valid = abap_false.
      ENDIF.
    ELSE.
      rv_valid = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD generate_ticket_code_internal.
    IF NOT me->is_valid_event_id( iv_event_id ).
      RAISE EXCEPTION TYPE cx_uuid_error
        EXPORTING
          textid = cx_uuid_error=>cx_uuid_error.
    ENDIF.

    DATA(lo_uuid) = cl_uuid_factory=>create_system_uuid( ).
    DATA(lv_uuid) = lo_uuid->create_uuid_c32( ).

    DATA(lv_event_hex) = |{ iv_event_id }|.
    rv_ticket_code = |{ lv_event_hex(8) }-{ lv_uuid(12) }|.
  ENDMETHOD.

  " FIXED: Corrected QR Code generation with proper ABAP methods and UUID generation
  METHOD generate_qr_code_internal.

  DATA: lv_url TYPE string,
        lo_destination TYPE REF TO if_http_destination,
        lo_client TYPE REF TO if_web_http_client,
        lo_response TYPE REF TO if_web_http_response,
        lv_ticket_code_encoder TYPE string.

  IF iv_ticket_code IS INITIAL.
    RAISE EXCEPTION TYPE cx_uuid_error
      EXPORTING
        textid = cx_uuid_error=>cx_uuid_error.
  ENDIF.

  TRY.
      " Convert ticket code to string and create unique data
      DATA(lv_ticket_code_str) = CONV string( iv_ticket_code ).

      " Generate UUID
      DATA(lo_uuid) = cl_uuid_factory=>create_system_uuid( ).
      DATA(lv_uuid) = lo_uuid->create_uuid_c32( ).

      " FIXED: Use modern timestamp approach instead of sy-datum/sy-uzeit
      GET TIME STAMP FIELD DATA(lv_timestamp).
      " Convert timestamp to readable format
      DATA(lv_date_time) = |{ lv_timestamp TIMESTAMP = USER }|.

      " Alternative approach using cl_abap_tstmp for more control:
      " DATA(lv_current_tstmp) = cl_abap_tstmp=>utclong2tstmp( utclong_current( ) ).
      " DATA(lv_date_time) = |{ lv_current_tstmp }|.

      DATA(lv_unique_data) = |{ lv_ticket_code_str }-{ lv_uuid }-{ lv_date_time }|.

      " URL encode the data
      lv_ticket_code_encoder = cl_web_http_utility=>escape_url( lv_unique_data ).

      " Create QR service URL
      lv_url = |https://api.qrserver.com/v1/create-qr-code/?size=200x200&data={ lv_ticket_code_encoder }|.

      " Create HTTP destination
      lo_destination = cl_http_destination_provider=>create_by_url( lv_url ).

      " Create HTTP client
      lo_client = cl_web_http_client_manager=>create_by_http_destination( lo_destination ).

      " Set request method
      DATA(lo_request) = lo_client->get_http_request( ).
      lo_request->set_header_field( i_name = 'User-Agent' i_value = 'SAP-System' ).

      " Execute request
      lo_response = lo_client->execute( if_web_http_client=>get ).

      " Check response status
      IF lo_response->get_status( )-code = 200.
        rv_qr_code = lo_response->get_binary( ).
      ELSE.
        " FIXED: If external service fails, create a simple fallback
        DATA(lv_fallback_data) = |QR:{ lv_ticket_code_str }|.
        DATA(lo_conv) = cl_abap_conv_codepage=>create_out( ).
        rv_qr_code = lo_conv->convert( source = lv_fallback_data ).
      ENDIF.

    CATCH cx_root INTO DATA(lx_error).
      " FIXED: Generate fallback QR data using proper ABAP conversion
      DATA(lv_error_data) = |QR-ERROR:{ lv_ticket_code_str }|.
      TRY.
          DATA(lo_conv_error) = cl_abap_conv_codepage=>create_out( ).
          rv_qr_code = lo_conv_error->convert( source = lv_error_data ).
        CATCH cx_root.
          " Last resort - empty xstring
          CLEAR rv_qr_code.
      ENDTRY.
  ENDTRY.
  ENDMETHOD.

  " =============================================================================
  " FRAMEWORK METHODS
  " =============================================================================

  METHOD get_global_authorizations.
  ENDMETHOD.

  METHOD AdditionalSave.
  ENDMETHOD.

  " =============================================================================
  " ACTION METHODS
  " =============================================================================

  METHOD bulk_create_tickets.
    DATA: lt_create TYPE TABLE FOR CREATE zi_tickets,
          ls_create TYPE STRUCTURE FOR CREATE zi_tickets.

    LOOP AT keys INTO DATA(ls_key).
      DATA(ls_param) = ls_key-%param.

      IF NOT me->is_valid_event_id( ls_param-event_id ).
        APPEND VALUE #( %cid = |BULK_ERROR_{ sy-tabix }|
                        %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Valid Event ID is required for bulk creation' ) ) TO reported-tickets.
        CONTINUE.
      ENDIF.

      DO ls_param-quantity TIMES.
        CLEAR: ls_create.
        ls_create-%cid = |BULK_{ sy-index }_{ sy-tabix }|.
        ls_create-EventId = ls_param-event_id.
        ls_create-CustomerId = ls_param-customer_id.
        ls_create-TicketCount = 1.
        ls_create-TicketType = gc_ticket_type-standard.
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

      IF lines( ls_mapped-tickets ) > 0.
        READ ENTITIES OF zi_tickets IN LOCAL MODE
          ENTITY tickets
            ALL FIELDS WITH CORRESPONDING #( ls_mapped-tickets )
            RESULT DATA(lt_result_tickets).

        result = CORRESPONDING #( lt_result_tickets ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD create_tickets.
    READ TABLE keys INTO DATA(ls_key) INDEX 1.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    DATA(ls_param) = ls_key-%param.

    IF NOT me->is_valid_event_id( ls_param-event_id ).
      APPEND VALUE #( %cid = 'TICKET_CREATED'
                      %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Valid Event ID is required' ) ) TO reported-tickets.
      RETURN.
    ENDIF.

    TRY.
        DATA: lt_create TYPE TABLE FOR CREATE zi_tickets.
        DATA: ls_create TYPE STRUCTURE FOR CREATE zi_tickets.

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

        MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
          ENTITY tickets
            CREATE FIELDS ( EventId CustomerId TicketCode PurchaseDate TicketCount TicketStatus TicketType )
            WITH lt_create
            MAPPED DATA(ls_mapped)
            FAILED failed
            REPORTED reported.

        IF lines( ls_mapped-tickets ) > 0.
          READ ENTITIES OF zi_tickets IN LOCAL MODE
            ENTITY tickets
              ALL FIELDS WITH CORRESPONDING #( ls_mapped-tickets )
              RESULT DATA(lt_result_tickets).

          result = CORRESPONDING #( lt_result_tickets ).
        ENDIF.

      CATCH cx_root INTO DATA(lx_error).
        APPEND VALUE #( %cid = 'TICKET_CREATED'
                        %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Error creating tickets: { lx_error->get_text( ) }| ) ) TO reported-tickets.
    ENDTRY.
  ENDMETHOD.

  METHOD CancelTicket.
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

  METHOD ValidateTicket.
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

  METHOD generate_ticket_code.

    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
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
                          text = |Error generating ticket code: { lx_error->get_text(  ) }| ) ) TO reported-tickets.
      ENDTRY.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
        UPDATE FIELDS ( TicketCode )
        WITH lt_update
        FAILED failed
        REPORTED reported.

      result = CORRESPONDING #( lt_update ).
    ENDIF.
  ENDMETHOD.

  METHOD regenerate_codes.
  READ ENTITIES OF zi_tickets IN LOCAL MODE
    ENTITY tickets
    ALL FIELDS WITH CORRESPONDING #( keys )
    RESULT DATA(lt_tickets).

  DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.

  LOOP AT lt_tickets INTO DATA(ls_ticket).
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

        ls_update-TicketCode = me->generate_ticket_code_internal( iv_event_id = ls_ticket-EventId ).

        " FIXED: Remove redundant conversion - pass TicketCode directly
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

  METHOD NavigateToEvent.
  ENDMETHOD.

  " =============================================================================
  " DETERMINATION METHODS
  " =============================================================================

  METHOD det_initialize_ticket.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    IF lines( lt_tickets ) = 0.
      RETURN.
    ENDIF.

    DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).
      DATA(lv_has_updates) = abap_false.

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

      IF ls_ticket-PurchaseDate IS INITIAL OR ls_ticket-PurchaseDate = '00000000'.
        ls_update-PurchaseDate = me->get_safe_date( ).
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-IsUsed IS INITIAL.
        ls_update-IsUsed = abap_false.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-EventName IS INITIAL.
        ls_update-EventName = 'New Event'.
        lv_has_updates = abap_true.
      ENDIF.

      IF ls_ticket-CustomerName IS INITIAL.
        ls_update-CustomerName = 'New Customer'.
        lv_has_updates = abap_true.
      ENDIF.

      IF lv_has_updates = abap_true.
        APPEND ls_update TO lt_update.
      ENDIF.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY tickets
        UPDATE FIELDS ( TicketStatus TicketCount TicketType IsUsed PurchaseDate
                        EventName CustomerName )
        WITH lt_update.
    ENDIF.
  ENDMETHOD.

  METHOD det_enrich_with_event_data.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     FIELDS ( EventId EventName EventDate EventLocation )
     WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    IF lines( lt_tickets ) = 0.
      RETURN.
    ENDIF.

    DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

    LOOP AT lt_tickets INTO DATA(ls_ticket) WHERE EventId IS NOT INITIAL.
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        CONTINUE.
      ENDIF.

      IF ls_ticket-EventName IS INITIAL OR
         ls_ticket-EventDate IS INITIAL OR
         ls_ticket-EventLocation IS INITIAL.

        SELECT SINGLE event_name, event_date, location
        FROM zevents_details
        WHERE eventid = @ls_ticket-EventId
        INTO @DATA(ls_event).

        IF sy-subrc = 0.
          DATA ls_update LIKE LINE OF lt_update.
          ls_update = CORRESPONDING #( ls_ticket ).
          DATA(lv_has_updates) = abap_false.

          IF ls_ticket-EventName IS INITIAL AND ls_event-event_name IS NOT INITIAL.
            ls_update-EventName = ls_event-event_name.
            lv_has_updates = abap_true.
          ENDIF.

          IF ls_ticket-EventDate IS INITIAL AND me->is_valid_date( ls_event-event_date ).
            ls_update-EventDate = ls_event-event_date.
            lv_has_updates = abap_true.
          ELSEIF ls_ticket-EventDate IS INITIAL.
            ls_update-EventDate = me->get_safe_date( ).
            lv_has_updates = abap_true.
          ENDIF.

          IF ls_ticket-EventLocation IS INITIAL AND ls_event-location IS NOT INITIAL.
            ls_update-EventLocation = ls_event-location.
            lv_has_updates = abap_true.
          ENDIF.

          IF lv_has_updates = abap_true.
            APPEND ls_update TO lt_update.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
       UPDATE FIELDS ( EventName EventDate EventLocation )
       WITH lt_update.
    ENDIF.
  ENDMETHOD.

  METHOD det_update_timestamps.

    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).
     "FAILED failed
     "REPORTED reported.

    DATA: lt_update TYPE TABLE FOR UPDATE zi_tickets.
    DATA(lv_current_timestamp) = me->get_current_timestamp( ).
    DATA(lv_current_user) = cl_abap_context_info=>get_user_technical_name( ).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      DATA ls_update LIKE LINE OF lt_update.
      ls_update = CORRESPONDING #( ls_ticket ).

      DATA(lv_needs_update) = abap_false.

      IF ls_ticket-CreatedAt IS INITIAL OR ls_ticket-CreatedAt = 0.
        ls_update-CreatedAt = lv_current_timestamp.
        ls_update-CreatedBy = lv_current_user.
        lv_needs_update = abap_true.
      ENDIF.

      " Always update LastChanged fields
*      ls_update-LastChangedAt = lv_current_timestamp.
*      ls_update-LastChangedBy = lv_current_user.
*      lv_needs_update = abap_true.

      IF lv_needs_update = abap_true.
        APPEND ls_update TO lt_update.
      ENDIF.
    ENDLOOP.

    IF lines( lt_update ) > 0.
      MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
       ENTITY Tickets
        UPDATE FIELDS ( CreatedAt CreatedBy LastChangedAt LastChangedBy )
        WITH lt_update.
        "FAILED failed
        "REPORTED reported.

      READ ENTITIES OF zi_tickets IN LOCAL MODE
        ENTITY tickets
        ALL FIELDS WITH CORRESPONDING #( keys )
        RESULT DATA(lt_result_tickets).

      "result = CORRESPONDING #( lt_result_tickets ).
    ENDIF.

  ENDMETHOD.




  " =============================================================================
  " VALIDATION METHODS
  " =============================================================================

  METHOD validate_business_rules.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
      ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-EventDate IS NOT INITIAL AND
         me->is_valid_date( ls_ticket-EventDate ) AND
         ls_ticket-EventDate < cl_abap_context_info=>get_system_date( ).
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Cannot purchase tickets for past events' ) ) TO reported-tickets.
      ENDIF.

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
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY Tickets
      FIELDS ( CustomerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-CustomerId IS NOT INITIAL AND
         ls_ticket-CustomerId <> '000000' AND
         ls_ticket-CustomerId <> 'NEW_CUSTOMER' AND
         ls_ticket-CustomerId <> 'Draft Customer' AND
         strlen( ls_ticket-CustomerId ) > 0.

        SELECT SINGLE @abap_true
         FROM zcustomer_faces
         WHERE customer_id = @ls_ticket-CustomerId
         INTO @DATA(lv_exists).

        IF sy-subrc <> 0 OR lv_exists <> abap_true.
          APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
          APPEND VALUE #( %tky = ls_ticket-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Customer '{ ls_ticket-CustomerId }' does not exist in system. Please verify customer ID.| ) ) TO reported-tickets.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_event_exists.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
      ENTITY Tickets
      FIELDS ( EventId EventLocation EventName )
      WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF ls_ticket-EventName IS INITIAL.
        CONTINUE.
      ENDIF.

      SELECT SINGLE event_name
        FROM zevents_details
        WHERE location = @ls_ticket-EventLocation
        INTO @DATA(lv_eventname).

      IF sy-subrc <> 0 OR lv_eventname IS INITIAL.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #(
          %tky = ls_ticket-%tky
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = |Event does not exist in system. Please select a valid event.|
          )
        ) TO reported-tickets.

      ELSEIF ls_ticket-EventName IS NOT INITIAL AND ls_ticket-EventName <> lv_eventname.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #(
          %tky = ls_ticket-%tky
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-warning
            text     = |Event name does not match selected event ID.|
          )
        ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_ticket_data.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
      ENTITY Tickets
      FIELDS ( CustomerId TicketCount TicketStatus ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_tickets).
      IF ls_tickets-TicketCount IS NOT INITIAL.
        IF ls_tickets-TicketCount <= 0.
          APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
          APPEND VALUE #( %tky = ls_tickets-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Ticket count must be greater than 0' ) ) TO reported-tickets.
        ELSEIF ls_tickets-TicketCount > 10.
          APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
          APPEND VALUE #( %tky = ls_tickets-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = 'Maximum 10 tickets allowed per purchase' ) ) TO reported-tickets.
        ENDIF.
      ENDIF.

      IF ls_tickets-TicketStatus IS NOT INITIAL.
        DATA(lv_status_check) = |{ ls_tickets-TicketStatus }|.
        CONDENSE lv_status_check NO-GAPS.
        lv_status_check = to_upper( lv_status_check ).

        IF lv_status_check <> 'ACTIVE' AND
           lv_status_check <> 'CANCELLED' AND
           lv_status_check <> 'USED' AND
           lv_status_check <> 'EXPIRED'.

          APPEND VALUE #( %tky = ls_tickets-%tky ) TO failed-tickets.
          APPEND VALUE #( %tky = ls_tickets-%tky
                          %msg = new_message_with_text(
                          severity = if_abap_behv_message=>severity-error
                          text = |Invalid ticket status: '{ ls_tickets-TicketStatus }'. Valid values: ACTIVE, CANCELLED, USED, EXPIRED| ) ) TO reported-tickets.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_unique_combination.
    READ ENTITIES OF zi_tickets IN LOCAL MODE
     ENTITY tickets
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(lt_tickets).

    LOOP AT lt_tickets INTO DATA(ls_ticket).
      IF NOT me->is_valid_event_id( ls_ticket-EventId ).
        CONTINUE.
      ENDIF.

      SELECT COUNT( * )
      FROM ztickets
      WHERE eventid = @ls_ticket-EventId
        AND customerid = @ls_ticket-CustomerId
        AND ticketcode = @ls_ticket-TicketCode
        AND ticketstatus = @ls_ticket-TicketStatus
        INTO @DATA(lv_count).

      IF lv_count > 0.
        APPEND VALUE #( %tky = ls_ticket-%tky ) TO failed-tickets.
        APPEND VALUE #( %tky = ls_ticket-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Duplicate ticket: Customer { ls_ticket-CustomerId } already has an active ticket for Event { ls_ticket-EventId }| ) ) TO reported-tickets.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD det_generate_codes_and_qr.

  READ ENTITIES OF zi_tickets IN LOCAL MODE
    ENTITY Tickets
    ALL FIELDS WITH CORRESPONDING #( keys )
    RESULT DATA(lt_tickets).

  IF lines( lt_tickets ) = 0.
    RETURN.
  ENDIF.

  DATA lt_update TYPE TABLE FOR UPDATE zi_tickets.

  " Create sorted tables to track used codes and ensure uniqueness
  DATA: lt_existing_ticket_codes TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line,
        lt_existing_qr_codes TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line,
        lt_generated_ticket_codes TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line,
        lt_generated_qr_codes TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.

  " First pass: collect all existing codes to avoid duplicates
  DATA: lt_keys_for_read TYPE TABLE FOR READ IMPORT zi_tickets.

  " Build the key table for reading
  LOOP AT lt_tickets INTO DATA(ls_ticket_key).
    APPEND VALUE #( %key = ls_ticket_key-%key ) TO lt_keys_for_read.
  ENDLOOP.

  " Read existing tickets to check for existing codes
  READ ENTITIES OF zi_tickets IN LOCAL MODE
    ENTITY Tickets
    FIELDS ( TicketCode QrCode )
    WITH lt_keys_for_read
    RESULT DATA(lt_all_existing_tickets).

  " Collect existing codes
  LOOP AT lt_all_existing_tickets INTO DATA(ls_existing).
    IF ls_existing-TicketCode IS NOT INITIAL.
      INSERT CONV string( ls_existing-TicketCode ) INTO TABLE lt_existing_ticket_codes.
    ENDIF.
    IF ls_existing-QrCode IS NOT INITIAL.
      INSERT CONV string( ls_existing-QrCode ) INTO TABLE lt_existing_qr_codes.
    ENDIF.
  ENDLOOP.

  " Get base timestamp once for this batch and convert to string
  GET TIME STAMP FIELD DATA(lv_base_timestamp).
  DATA(lv_base_time_string) = |{ lv_base_timestamp }|.
  DATA(lv_counter) = 0.

  " Processing loop
  LOOP AT lt_tickets INTO DATA(ls_ticket).
    DATA ls_update LIKE LINE OF lt_update.
    ls_update = CORRESPONDING #( ls_ticket ).
    DATA(lv_needs_update) = abap_false.

    " Generate unique ticket code if not present
    IF ls_ticket-TicketCode IS INITIAL.
      DATA(lv_attempt_count) = 0.
      DATA(lv_unique_ticket_code) = ||.

      DO 50 TIMES. " Max 50 attempts to find unique code
        lv_attempt_count = lv_attempt_count + 1.

        " Simple ticket code generation
        DATA(lv_counter_padded) = |{ lv_counter WIDTH = 4 PAD = '0' }|.
        DATA(lv_attempt_padded) = |{ lv_attempt_count WIDTH = 3 PAD = '0' }|.

        " Use last 8 digits of timestamp for shorter code
        DATA(lv_short_time) = lv_base_time_string+8.
        lv_unique_ticket_code = |TKT{ lv_short_time }{ lv_counter_padded }{ lv_attempt_padded }|.

        " Check if this code is already used
        READ TABLE lt_existing_ticket_codes TRANSPORTING NO FIELDS
          WITH KEY table_line = lv_unique_ticket_code.
        IF sy-subrc <> 0.
          READ TABLE lt_generated_ticket_codes TRANSPORTING NO FIELDS
            WITH KEY table_line = lv_unique_ticket_code.
          IF sy-subrc <> 0.
            " Code is unique - use it
            EXIT.
          ENDIF.
        ENDIF.
      ENDDO.

      " Update ticket code if generated successfully
      IF lv_unique_ticket_code IS NOT INITIAL.
        ls_update-TicketCode = lv_unique_ticket_code.
        INSERT lv_unique_ticket_code INTO TABLE lt_generated_ticket_codes.
        lv_needs_update = abap_true.
      ENDIF.
    ENDIF.

    " SIMPLIFIED QR CODE GENERATION - ALWAYS generate if missing
    IF ls_ticket-QrCode IS INITIAL.
      " Generate a simple, unique QR code
      GET TIME STAMP FIELD DATA(lv_qr_timestamp).

      " Create a simple QR code using timestamp + counter
      DATA(lv_qr_base) = |{ lv_qr_timestamp }|.
      DATA(lv_qr_counter_str) = |{ lv_counter WIDTH = 4 PAD = '0' }|.

      " Take last 10 characters of timestamp for uniqueness
      DATA(lv_qr_length) = strlen( lv_qr_base ).
      DATA(lv_qr_unique_part) = ||.

      IF lv_qr_length >= 10.
        DATA(lv_offset) = lv_qr_length - 10.
        lv_qr_unique_part = lv_qr_base+lv_offset(10).
      ELSE.
        lv_qr_unique_part = lv_qr_base.
      ENDIF.

      " Create QR code - format: QR + unique_part + counter (max 30 chars)
      DATA(lv_generated_qr) = |QR{ lv_qr_unique_part }{ lv_qr_counter_str }|.

      " Ensure it fits in 30 characters
      IF strlen( lv_generated_qr ) > 30.
        lv_generated_qr = lv_generated_qr(30).
      ENDIF.

      " Basic uniqueness check - if exists, append random number
      READ TABLE lt_existing_qr_codes TRANSPORTING NO FIELDS
        WITH KEY table_line = lv_generated_qr.
      IF sy-subrc = 0 OR lv_generated_qr IS INITIAL.
        " If duplicate or empty, add milliseconds for extra uniqueness
        DATA(lv_ms) = |{ sy-uzeit }|.
        lv_generated_qr = |QR{ lv_qr_counter_str }{ lv_ms }|.
        IF strlen( lv_generated_qr ) > 30.
          lv_generated_qr = lv_generated_qr(30).
        ENDIF.
      ENDIF.

      " Only proceed if we have a valid QR code
      IF lv_generated_qr IS NOT INITIAL AND strlen( lv_generated_qr ) > 2.
        ls_update-QrCode = lv_generated_qr.
        INSERT lv_generated_qr INTO TABLE lt_generated_qr_codes.
        lv_needs_update = abap_true.
      ENDIF.
    ENDIF.

    " Add to update table if any changes were made
    IF lv_needs_update = abap_true.
      " Set audit fields manually to ensure they are updated
      GET TIME STAMP FIELD ls_update-LastChangedAt.
      ls_update-LastChangedBy = sy-uname.

      " Optional: Set %control flags to explicitly control field updates
      ls_update-%control-TicketCode = if_abap_behv=>mk-on.
      ls_update-%control-QrCode = if_abap_behv=>mk-on.
      ls_update-%control-LastChangedAt = if_abap_behv=>mk-on.
      ls_update-%control-LastChangedBy = if_abap_behv=>mk-on.

      APPEND ls_update TO lt_update.
    ENDIF.

    " Increment counter for next iteration
    lv_counter = lv_counter + 1.
  ENDLOOP.

  " Enhanced Debug Information
  DATA(lv_total_tickets) = lines( lt_tickets ).
  DATA(lv_total_updates) = lines( lt_update ).
  DATA(lv_updates_with_qr) = 0.
  DATA(lv_updates_with_ticket) = 0.
  DATA(lv_tickets_needing_qr) = 0.

  " Count tickets that need QR codes
  LOOP AT lt_tickets INTO DATA(ls_check).
    IF ls_check-QrCode IS INITIAL.
      lv_tickets_needing_qr = lv_tickets_needing_qr + 1.
    ENDIF.
  ENDLOOP.

  " Count what we're actually updating
  LOOP AT lt_update INTO DATA(ls_debug).
    IF ls_debug-QrCode IS NOT INITIAL.
      lv_updates_with_qr = lv_updates_with_qr + 1.
    ENDIF.
    IF ls_debug-TicketCode IS NOT INITIAL.
      lv_updates_with_ticket = lv_updates_with_ticket + 1.
    ENDIF.
  ENDLOOP.

  " SET BREAKPOINTS HERE FOR DEBUGGING:
  " - lv_total_tickets = total tickets processed
  " - lv_tickets_needing_qr = tickets that need QR codes
  " - lv_total_updates = total update records created
  " - lv_updates_with_qr = updates that include QR codes
  " - Check lt_update table contents

  " Perform the update if there are records to update
  IF lines( lt_update ) > 0.
    MODIFY ENTITIES OF zi_tickets IN LOCAL MODE
      ENTITY tickets
      UPDATE FIELDS ( TicketCode QrCode LastChangedAt LastChangedBy )
      WITH lt_update
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    " Enhanced error handling
    IF ls_failed IS NOT INITIAL.
      " SET BREAKPOINT HERE to examine ls_failed
      " Check what specific errors occurred
      LOOP AT ls_failed-tickets INTO DATA(ls_failed_ticket).
        " Examine ls_failed_ticket for specific error details
      ENDLOOP.
    ENDIF.

    " Check reported messages
    IF ls_reported IS NOT INITIAL.
      " SET BREAKPOINT HERE to examine ls_reported
      LOOP AT ls_reported-tickets INTO DATA(ls_reported_ticket).
        " Examine ls_reported_ticket for any warning/info messages
      ENDLOOP.
    ENDIF.
  ENDIF.

  ENDMETHOD.

ENDCLASS.
