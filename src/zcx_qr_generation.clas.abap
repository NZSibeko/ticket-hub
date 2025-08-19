CLASS zcx_qr_generation DEFINITION
  PUBLIC
  FINAL
  INHERITING FROM cx_static_check
  CREATE PUBLIC .

  PUBLIC SECTION.
    METHODS constructor
      IMPORTING
       iv_reason TYPE string OPTIONAL.
  PROTECTED SECTION.
  PRIVATE SECTION.
ENDCLASS.



CLASS ZCX_QR_GENERATION IMPLEMENTATION.


   METHOD constructor ##ADT_SUPPRESS_GENERATION.
     super->constructor( ).
     me->previous = previous.
     me->textid = iv_reason.
   ENDMETHOD.
ENDCLASS.
