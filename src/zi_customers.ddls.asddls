@AccessControl.authorizationCheck: #CHECK
@EndUserText.label: 'CDS view entity for ZCUSTOMER_FACES'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZI_CUSTOMERS as select from zcustomer_faces
{
    key customer_id as CustomerId,
    face_data as FaceData,
    image_ref as ImageRef,
    created_at as CreatedAt,
    created_by as CreatedBy,
    last_verified as LastVerified

}
