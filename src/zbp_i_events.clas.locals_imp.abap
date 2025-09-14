CLASS lhc_Events DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PUBLIC SECTION.
    INTERFACES if_abap_behv.
  PRIVATE SECTION.


    METHODS get_instance_authorizations FOR INSTANCE AUTHORIZATION
      IMPORTING keys REQUEST requested_authorizations FOR Events RESULT result.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Events RESULT result.

    METHODS generate_tickets FOR MODIFY
      IMPORTING keys FOR ACTION Events~generate_tickets RESULT result.

    METHODS get_event_manager FOR MODIFY
      IMPORTING keys FOR ACTION Events~get_event_manager RESULT result.

    METHODS set_initial_values FOR MODIFY
      IMPORTING keys FOR ACTION Events~set_initial_values RESULT result.

    METHODS validate_event_dates FOR MODIFY
      IMPORTING keys FOR ACTION Events~validate_event_dates RESULT result.

    METHODS validate_capacity FOR VALIDATE ON SAVE
      IMPORTING keys FOR Events~validate_capacity.

    METHODS validate_event_info FOR VALIDATE ON SAVE
      IMPORTING keys FOR Events~validate_event_info.

    METHODS refresh_attendee_count FOR MODIFY
      IMPORTING keys FOR ACTION Events~refresh_attendee_count RESULT result.

    METHODS setAuditFields FOR DETERMINE ON SAVE
      IMPORTING keys FOR Events~setAuditFields.



    " Private helper methods
    METHODS check_admin_authorization
      IMPORTING
                iv_user            TYPE string
      RETURNING VALUE(rv_is_admin) TYPE abap_bool.

    METHODS is_valid_date_range
      IMPORTING
                iv_start_date   TYPE dats
                iv_end_date     TYPE dats
      RETURNING VALUE(rv_valid) TYPE abap_bool.

    METHODS generate_event_id
      RETURNING VALUE(rv_event_id) TYPE string.

ENDCLASS.

CLASS lhc_Events IMPLEMENTATION.

  METHOD get_instance_authorizations.


    " Get current technical user
    DATA lv_user TYPE syuname.
    lv_user = cl_abap_context_info=>get_user_technical_name( ).


    LOOP AT keys INTO DATA(key).

      " Admin check - to be replaced with proper role/ authorization logic
      DATA is_admin TYPE abap_boolean VALUE abap_false.

      " TODO: Replace with real check, for now assume admin if user = 'ADMIN_USER'
      IF lv_user = 'ADMIN_USER'.
        is_admin = abap_true.
      ENDIF.

      IF is_admin = abap_true.

        " Admin has full access
        APPEND VALUE #(

                          %tky    = key-%tky
                          %update = if_abap_behv=>auth-allowed
                          %delete = if_abap_behv=>auth-allowed
                          %action-generate_tickets = if_abap_behv=>auth-allowed

                      ) TO result.

      ELSE.

        " Default: no permission unless manager match
        DATA is_event_manager TYPE abap_boolean VALUE abap_false.

        " Check if user is event manager for the given key
        READ ENTITIES OF zi_events IN LOCAL MODE
          ENTITY Events
          FIELDS ( manager_id ) WITH VALUE #( ( %tky = key-%tky ) )
          RESULT DATA(events).

        " Defensive: Check if read succeeded and entry exist.
        IF lines( events ) > 0 AND events[ 1 ]-manager_id = lv_user.
          is_event_manager = abap_true.
        ELSE.
          is_event_manager = abap_false.
        ENDIF.

        IF is_event_manager = abap_true.
          " Even manager has partial access
          APPEND VALUE #(
                          %tky    = key-%tky
                           %update = if_abap_behv=>auth-allowed
                           %action-generate_tickets = if_abap_behv=>auth-allowed

                           ) TO result.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD get_global_authorizations.
    " get current user
    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

    " Check if user has administrative rights
    DATA(lv_is_admin) = check_admin_authorization( lv_user ).

    " Set global authorization based on user role
    IF lv_is_admin = abap_true.
      " Admin user can create, read, update and delete events globally
      result-%create = if_abap_behv=>auth-allowed.
    ELSE.
      " Regular users can also create events (they become managers)
      result-%create = if_abap_behv=>auth-allowed.

    ENDIF.
  ENDMETHOD.

  METHOD generate_tickets.

    " Read event data
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     FIELDS ( eventid max_attendees current_attendees ) WITH CORRESPONDING #( keys )
     RESULT DATA(events).

    "Prepare action parameters for ticket creating
    DATA tickets_to_create TYPE TABLE FOR ACTION IMPORT zi_tickets~bulk_create_tickets.


    LOOP AT events INTO DATA(ls_event).

      " Validate event capacity (max attendees)
      IF ls_event-current_attendees >= ls_event-max_attendees.
        APPEND VALUE #(
                       %tky = ls_event-%tky
                       %msg = new_message(
                                           id = 'ZE_TICKETS'
                                           number = '001'
                                           severity = if_abap_behv_message=>severity-error
                                           ) ) TO reported-events.
        CONTINUE.
      ENDIF.
      " Get ticket_param
      READ TABLE keys ASSIGNING FIELD-SYMBOL(<fs_key>)
       WITH KEY %tky = ls_event-%tky.

      IF sy-subrc <> 0 OR <fs_key>-%param IS INITIAL.
        CONTINUE.
      ENDIF.
      " Get ticket count from parameters
      DATA(ticket_param) = keys[ KEY entity %tky = ls_event-%tky ]-%param.
      DATA(ticket_count) = ticket_param-ticket_count.

      " Prepare ticket creation action
      APPEND VALUE #(
                      EventId = ls_event-EventId
                      TicketCount = ticket_param-ticket_count
                      TicketStatus = 'AVAILABLE'
                        ) TO tickets_to_create.

      " Update event with new attendees
      MODIFY ENTITIES OF zi_events IN LOCAL MODE
       ENTITY Events
       UPDATE SET FIELDS WITH VALUE #(
       (  %tky = ls_event-%tky
          current_attendees = ls_event-current_attendees + ticket_count
          %control-current_attendees = if_abap_behv=>mk-on ) ).

    ENDLOOP.

    " Return updated event data
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     ALL FIELDS WITH CORRESPONDING #( keys )
     RESULT DATA(updated_events).

    result = VALUE #( FOR event IN updated_events
                    ( %tky = event-%tky
                      %param = event ) ).

  ENDMETHOD.

  METHOD get_event_manager.
    " Read event data to get manager information
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     FIELDS ( eventid manager_id ) WITH CORRESPONDING #( keys )
     RESULT DATA(events).

    " Process each event
    LOOP AT events INTO DATA(event).
      " Validate that manager ID exist
      IF event-manager_id IS INITIAL.
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Event { event-eventid } has no assigned manager| ) )
                        TO reported-events.
        CONTINUE.
      ENDIF.

      " Return manager information
      APPEND VALUE #(
        %tky = event-%tky
        %param = VALUE #(
          event_id = event-eventid
          manager_id = event-manager_id
        )
      ) TO result.

    ENDLOOP.
  ENDMETHOD.

  METHOD set_initial_values.
    " Read existing event data
    READ ENTITIES OF zi_events IN LOCAL MODE
      ENTITY Events
      ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(events)
      REPORTED DATA(ls_reported)
      FAILED DATA(ls_failed).

    " Handle read errors
    IF ls_failed-events IS NOT INITIAL.
      APPEND LINES OF ls_failed-events TO failed-events.
      APPEND LINES OF ls_reported-events TO reported-events.
    ENDIF.

    " Prepare result with default values for new events
    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
    DATA(lv_timestamp) = cl_abap_context_info=>get_system_time( ).
    DATA(lv_date) = cl_abap_context_info=>get_system_date( ).

    result = VALUE #( FOR event IN events
                      ( %tky = event-%tky
                        %param = VALUE #(
                          eventid = COND #( WHEN event-created_by IS INITIAL THEN generate_event_id( ) ELSE event-eventid )
                          event_status = COND #( WHEN event-created_by IS INITIAL THEN 'DRAFT' ELSE event-event_status )
                          manager_id = COND #( WHEN event-created_by IS INITIAL THEN lv_user ELSE event-manager_id )
                          current_attendees = COND #( WHEN event-created_by IS INITIAL THEN 0 ELSE event-current_attendees )
                          max_attendees = COND #( WHEN event-created_by IS INITIAL THEN 100 ELSE event-max_attendees )
                          ticket_price = COND #( WHEN event-created_by IS INITIAL THEN '0.00' ELSE event-ticket_price )
                          event_date = COND #( WHEN event-created_by IS INITIAL THEN lv_date ELSE event-event_date )
                          created_by = COND #( WHEN event-created_by IS INITIAL THEN lv_user ELSE event-created_by )
                          created_at = COND #( WHEN event-created_by IS INITIAL THEN lv_timestamp ELSE event-created_at )
                          last_changed_by = COND #( WHEN event-created_by IS INITIAL THEN lv_user ELSE event-last_changed_by )
                          last_changed_at = COND #( WHEN event-created_by IS INITIAL THEN lv_timestamp ELSE event-last_changed_at )
                        ) ) ).
  ENDMETHOD.

  " Helper method to generate unique Event IDs
  METHOD generate_event_id.
    TRY.
        " Generate unique Event ID using UUID
        DATA(lo_uuid) = cl_uuid_factory=>create_system_uuid( ).
        rv_event_id   = lo_uuid->create_uuid_c32( ).

        " Remove hyphens for cleaner ID
        REPLACE ALL OCCURRENCES OF '-' IN rv_event_id WITH ''.

        " Optional: Prefix with EVT for readability
        rv_event_id = |EVT{ rv_event_id }|.

      CATCH cx_uuid_error.
        " Absolute worst-case fallback: date-time stamp
        DATA(lv_timestamp) = cl_abap_context_info=>get_system_time( ).
        DATA(lv_date)      = cl_abap_context_info=>get_system_date( ).

        rv_event_id = |EVT{ lv_date }{ lv_timestamp }|.
    ENDTRY.
  ENDMETHOD.


  METHOD validate_event_dates.
    " Read event date field
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     FIELDS ( start_date end_date ) WITH CORRESPONDING #( keys )
     RESULT DATA(events).

    LOOP AT events INTO DATA(event).
      " Check if dates are provided
      IF event-start_date IS INITIAL OR event-end_date IS INITIAL.
        APPEND VALUE #( %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event start and end date are mandatory' ) )
                        TO reported-events.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        CONTINUE.
      ENDIF.

      " Validate date range
      IF is_valid_date_range( iv_start_date = event-start_date
                              iv_end_date   = event-end_date ).
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text     = 'Event end date must be after the start date ' ) )
                        TO reported-events.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        CONTINUE.
      ENDIF.

      " Success case - return validated data
      APPEND VALUE #(
                      %tky = event-%tky
                      %param = event )
                      TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD validate_capacity.
    " validate max attendees is positive
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     FIELDS ( max_attendees ) WITH CORRESPONDING #( keys )
     RESULT DATA(events).

    LOOP AT events INTO DATA(event).
      IF event-max_attendees <= 0.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message(
                                            id = 'ZE_EVENTS'
                                            number = '003'
                                            severity = if_abap_behv_message=>severity-error )
                                            %element-max_attendees = if_abap_behv=>mk-on )
                                            TO reported-events.
      ENDIF.
    ENDLOOP.


  ENDMETHOD.

  METHOD validate_event_info.
    " Read event information fields
    READ ENTITIES OF zi_events IN LOCAL MODE
     ENTITY Events
     FIELDS ( event_name description location max_attendees ) WITH CORRESPONDING #( keys )
     RESULT DATA(events).

    LOOP AT events INTO DATA(event).
      " Validate event name
      IF event-event_name IS INITIAL.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        APPEND VALUE #(
                        %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event name is mandatory ' ) )
                        TO reported-events.
      ENDIF.

      " Validate location
      IF event-Location IS INITIAL.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event venue is mandatory' ) )
                        TO reported-events.
      ENDIF.

      " Validate description length ( optional but if provided should be meaningful )
      IF event-description IS NOT INITIAL AND strlen( event-Description ) < 10.
        APPEND VALUE #( %tky = event-%tky ) TO failed-events.
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = 'Event description should atleast 10 characters long' ) )
                        TO reported-events.
      ENDIF.

      " Additional capacity validation ( complement to validate_capacity )
      IF event-current_attendees > 1000.
        APPEND VALUE #(
                       %tky = event-%tky
                       %msg = new_message_with_text(
                       severity = if_abap_behv_message=>severity-error
                       text = 'Large event capacity detected - please verify if venue can accomodate' ) )
                       TO reported-events.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD refresh_attendee_count.
    " Read current event data
    READ ENTITIES OF zi_events IN LOCAL MODE
    ENTITY Events
    FIELDS ( eventid current_attendees ) WITH CORRESPONDING #( keys )
    RESULT DATA(events).

    " Calculate actual attendee count from tickets
    DATA: attendees_counts TYPE TABLE OF zi_events.

    LOOP AT events INTO DATA(event).
      " Gets count of Sold/reserved tickets for this event
      " This would typically query the tickets entity
      SELECT COUNT(*)
             FROM zi_tickets
             WHERE EventId = @event-EventId
             AND ( TicketStatus = 'SOLD' OR TicketStatus = 'RESERVED' )
             INTO @DATA(lv_actual_count).

      " Update event with actual attendee count
      MODIFY ENTITIES OF zi_events IN LOCAL MODE
       ENTITY Events
       UPDATE SET FIELDS WITH VALUE #(
         ( %tky = event-%tky
           current_attendees = lv_actual_count
           last_changed_by    = cl_abap_context_info=>get_user_technical_name( )
           last_changed_at    = cl_abap_context_info=>get_system_time( )
           %control-current_attendees = if_abap_behv=>mk-on
           %control-last_changed_by    = if_abap_behv=>mk-on
           %control-last_changed_at    = if_abap_behv=>mk-on
            )
          ).

      " Add success message if count was updated
      IF lv_actual_count <> event-current_attendees.
        APPEND VALUE #( %tky = event-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-error
                        text = |Attendees count refreshed from { event-current_attendees } to { lv_actual_count }| ) )
                        TO reported-events.
      ENDIF.
    ENDLOOP.

    READ ENTITIES OF zi_events IN LOCAL MODE
    ENTITY Events
    ALL FIELDS WITH CORRESPONDING #( keys )
    RESULT DATA(updated_events).

    result = VALUE #( FOR ls_event IN updated_events
                     ( %tky = event-%tky
                       %param = event ) ).
  ENDMETHOD.

  " Helper methods
  METHOD check_admin_authorization.
    " TODO: Replace with proper authorization check using PFCG roles
    " For now, simple user check
    IF iv_user = 'ADMIN_USER' OR iv_user = 'SYSTEM_ADMIN'.
      rv_is_admin = abap_true.
    ELSE.
      " Check for admin role assignment (placeholder)
      " AUTHORITY-CHECK OBJECT 'ZE_EVENT_ADM' ID 'ACTVT' FIELD '01'.
      " IF sy-subrc = 0.
      "   rv_is_admin = abap_true.
      " ENDIF.
      rv_is_admin = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD is_valid_date_range.

    " Check if end date is after start date
    IF iv_end_date < iv_start_date.
      rv_valid = abap_false.
    ELSE.
      rv_valid = abap_true.
    ENDIF.

    " Additional validation: Events should not be in the past
    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).
    IF iv_start_date < lv_today.
      rv_valid = abap_false.
    ENDIF.
  ENDMETHOD.

  METHOD setAuditFields.
    IF keys[ 1 ]-%is_draft = abap_true.
      RETURN.
    ENDIF.

    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
    DATA(lv_timestamp) = cl_abap_context_info=>get_system_time( ).
    DATA(lv_date) = cl_abap_context_info=>get_system_date( ).

    READ ENTITIES OF zi_events IN LOCAL MODE
      ENTITY Events
      FIELDS ( created_by eventid event_status manager_id ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_events).

    DATA lt_update_data TYPE TABLE FOR UPDATE zi_events\\Events.

    LOOP AT keys INTO DATA(key).
      DATA(lv_is_new) = abap_false.
      READ TABLE lt_events INTO DATA(ls_event) WITH KEY %tky = key-%tky.
      IF sy-subrc = 0 AND ls_event-created_by IS INITIAL.
        lv_is_new = abap_true.
      ENDIF.

      DATA: lv_event_id          TYPE string,
            lv_created_by        TYPE string,
            lv_created_at        TYPE timestamp,
            lv_event_status      TYPE string,
            lv_manager_id        TYPE string,
            lv_current_attendees TYPE i,
            lv_max_attendees     TYPE i,
            lv_ticket_price      TYPE string,
            lv_event_date        TYPE dats.

      IF lv_is_new = abap_true.
        lv_event_id = generate_event_id( ).
        lv_created_by = lv_user.
        lv_created_at = lv_timestamp.
        lv_event_status = 'DRAFT'.
        lv_manager_id = lv_user.
        lv_current_attendees = 0.
        lv_max_attendees = 100.
        lv_ticket_price = '0.00'.
        lv_event_date = lv_date.
      ELSE.
        lv_event_id = ls_event-eventid.
        lv_created_by = ls_event-created_by.
        lv_created_at = ls_event-created_at.
        lv_event_status = ls_event-event_status.
        lv_manager_id = ls_event-manager_id.
        lv_current_attendees = ls_event-current_attendees.
        lv_max_attendees = ls_event-max_attendees.
        lv_ticket_price = ls_event-ticket_price.
        lv_event_date = ls_event-event_date.
      ENDIF.

      APPEND VALUE #(
        %tky = key-%tky
        last_changed_by = lv_user
        last_changed_at = lv_timestamp
        %control-last_changed_by = if_abap_behv=>mk-on
        %control-last_changed_at = if_abap_behv=>mk-on
        created_by = lv_created_by
        created_at = lv_created_at
        %control-created_by = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        %control-created_at = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        eventid = lv_event_id
        %control-eventid = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        event_status = lv_event_status
        %control-event_status = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        manager_id = lv_manager_id
        %control-manager_id = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        current_attendees = lv_current_attendees
        %control-current_attendees = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        max_attendees = lv_max_attendees
        %control-max_attendees = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        ticket_price = lv_ticket_price
        %control-ticket_price = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
        event_date = lv_event_date
        %control-event_date = COND #( WHEN lv_is_new = abap_true THEN if_abap_behv=>mk-on ELSE if_abap_behv=>mk-off )
      ) TO lt_update_data.
    ENDLOOP.

    IF lt_update_data IS NOT INITIAL.
      MODIFY ENTITIES OF zi_events IN LOCAL MODE
        ENTITY Events
        UPDATE FROM lt_update_data
        REPORTED DATA(lt_reported)
        FAILED DATA(lt_failed).

      "APPEND LINES OF lt_reported-events TO reported-events.
      "APPEND LINES OF lt_failed-events TO failed-events.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
