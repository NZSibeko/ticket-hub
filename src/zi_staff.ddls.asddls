@EndUserText.label: 'abstract class'
define abstract entity zi_staff
  
{
    event_id    : abap.char( 20 );
    name        : abap.char( 20 );
    surname     : abap.char( 20 );
    employee_no : abap.numc( 10 );
    manager_id  : abap.int4;
    is_active   : abap.char( 1  );
    status      : abap.char( 10 );
}
