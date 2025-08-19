@EndUserText.label: 'Ticket Creation Parameter'
define abstract entity zticket_create_params
 
{
  event_id        : z_event_id;
  customer_id     : z_customer_no;
  ticket_code     : abap.numc(10);
  qr_code         : abap.char(1);
  ticket_status   : abap.char(10);
  purchase_date   : abap.dats;
  quantity        : abap.numc( 20 );
}
