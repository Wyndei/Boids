#[compute]
#version 450




layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;



const float PI = 3.1415926535897932384626433832795;
const float G  = 9.81;





void jonswap(float omega, float hs, float tp, float gamma);





void main(){



}



// omega   : spectral
// tp      : peak period
// gamma   : peakedness
// sigma_a : 
// sigma_b :

//
//
// wp = 2PI/ tp
void jonswap(float omega, float hs, float tp, float gamma){
    if (omega <= 0.0){return 0.0;}

    float wp = (2.0 * PI) / tp;

}