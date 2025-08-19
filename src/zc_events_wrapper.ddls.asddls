@EndUserText.label: 'Wrapper for ZC_EVENTS'
define abstract entity ZC_EVENTS_WRAPPER
  
{
    key eventid       : abap.char(20);
    event_name        : abap.char(20);
    event_date        : abap.dats;
    event_time        : abap.tims;
    start_date        : abap.dats;
    end_date          : abap.dats;
    event_status      : abap.char(10);
    location          : abap.char(100);
    description       : abap.char(255);
    image_url         : abap.char(255);
    ticket_price      : abap.char(10);
    max_attendees     : int4;
    current_attendees : abap.int4;
    manager_id        : abap.int4;
    created_at        : abp_creation_tstmpl;
    created_by        : abp_creation_user;
    last_changed_at   : abp_creation_tstmpl;
    last_changed_by   : abp_creation_user;
}
