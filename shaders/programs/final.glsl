// GBuffer - Final
// Written by Kevin Edzenga, ProcStack; 2022-2024
//

/* -- -- -- -- -- --
  -Shadow Pass is not being used.
    Buffer currently has Sun Shadow written to it
    Should be block luminance;
      Transparent blocks included
   -- -- -- -- -- -- 
  Notes :
    Highlighted Block edge thickness is set in gbuffer_basic.glsl
   
*/


#ifdef VSH

uniform sampler2D gnormal;
uniform float aspectRatio;
uniform float viewWidth;
uniform float viewHeight;
uniform float sunAngle;

uniform vec3 sunPosition;

varying vec2 texcoord;
varying vec2 res;

varying vec3 sunWorldPos;
varying float dayNight;

void main() {
  
  gl_Position = ftransform();
  texcoord = (gl_MultiTexCoord0).xy;
  
  res = vec2( 1.0/viewWidth, 1.0/viewHeight);
	
  dayNight = step(.5,fract(sunAngle*2.0));
}
#endif

#ifdef FSH

/* --
const int gcolorFormat = RGBA8;
const int gdepthFormat = RGBA16;
const int gnormalFormat = RGB10_A2;
const float eyeBrightnessHalflife = 4.0f;
 -- */
 
#include "/shaders.settings"
#include "utils/mathFuncs.glsl"

uniform sampler2D colortex0; // Diffuse Pass
uniform sampler2D colortex1; // Depth Pass
uniform sampler2D colortex2; // Normal Pass

uniform sampler2D shadowcolor0;
uniform sampler2D shadowcolor1;

uniform sampler2D gaux1; // Bind 7;
uniform sampler2D gaux2; // Bind 8; 40% Res Glow Pass
uniform sampler2D gaux3; // Bind 9; 30% Res Glow Pass
uniform sampler2D gaux4; // Bind 10; 30% Res Glow Pass
uniform sampler2D colortex9; // Bind 17; Crepuscular Rays
uniform sampler2D colortex10; // Bind 18; Reflection Map

uniform sampler2D gcolor;
uniform sampler2D gdepth;
uniform sampler2D gnormal;
uniform sampler2D composite;
uniform vec3 sunVec;
uniform vec3 sunPosition;
uniform mat4 shadowProjection;
uniform int isEyeInWater;
uniform vec2 texelSize;
uniform float aspectRatio;
uniform float viewWidth;
uniform float viewHeight;
uniform float near;
uniform float far;
uniform vec3 fogColor;
uniform vec3 skyColor; 
uniform float rainStrength;
uniform int worldTime;
uniform float nightVision;
uniform float texelSizeX;
uniform float texelSizeY;

uniform int biome;

uniform float darknessFactor; //                   strength of the darkness effect (0.0-1.0)
uniform float darknessLightFactor; //              lightmap variations caused by the darkness effect (0.0-1.0) 

const float eyeBrightnessHalflife = 4.0f;
uniform ivec2 eyeBrightnessSmooth;

uniform float InTheEnd;

varying vec2 texcoord;

varying vec2 res;
varying float dayNight;

  
// -- -- -- -- -- -- -- --
// -- Box Blur Sampler  -- --
// -- -- -- -- -- -- -- -- -- --
vec4 boxSample( sampler2D tex, vec2 uv, vec2 reachMult, float blend ){

  vec2 curUVOffset;
  vec4 curCd;
  
  vec4 blendCd = texture2D(tex, uv);
  
  curUVOffset = reachMult * vec2( -1.0, -1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  curUVOffset = reachMult * vec2( -1.0, 0.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  curUVOffset = reachMult * vec2( -1.0, 1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  
  curUVOffset = reachMult * vec2( 0.0, -1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  curUVOffset = reachMult * vec2( 0.0, 1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  
  curUVOffset = reachMult * vec2( 1.0, -1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  curUVOffset = reachMult * vec2( 1.0, 0.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  curUVOffset = reachMult * vec2( 1.0, 1.0 );
  curCd = texture2D(tex, uv+curUVOffset);
  blendCd = mix( blendCd, curCd, blend);
  
  return blendCd;
}


// -- -- -- -- -- -- -- -- -- -- -- -- --
// -- Depth & Normal LookUp & Blending -- --
// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
void edgeLookUp(  sampler2D txColor, sampler2D txDepth, sampler2D txNormal,
                  vec2 uv, vec2 uvOffset,
                  float depthRef, vec3 normalRef, float thresh,
                  inout vec3 avgNormal, inout float innerEdge, inout float outerEdge ){

  vec2 uvDepthLimit = uv+uvOffset;
  vec2 uvNormalLimit = uv+uvOffset*1.5;
  float curDepth = 1.0-texture2D(txDepth, uvDepthLimit).a;
  vec3 curNormal = texture2D(txNormal, uvNormalLimit).rgb*2.0-1.0;
  
  float curNormalDot = 1.0-abs(dot(normalRef, curNormal));
  curNormalDot *= curNormalDot;
  //curDepth = max(0.0, abs(curDepth - depthRef)-.009)*50.5;
  curDepth = clamp( (abs(curDepth - depthRef)-.0075)*8.0,0.0,1.0);

  float curInf = step( curDepth, thresh );

  innerEdge = mix( innerEdge, curNormalDot, .125*curInf );
  outerEdge = max( outerEdge, curDepth );
  avgNormal = (mix( avgNormal, curNormal, .125*curInf ));
  
}


// -- -- -- -- -- -- -- -- -- -- -- -- --
// -- Sample Depth & Normals; 3x3 - -- -- --
// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
// TODO : Implement Base Quality by using Cross instead of 3x3
void findEdges( sampler2D txColor, sampler2D txDepth, sampler2D txNormal,
                vec2 uv, vec2 txRes,
                float depthRef, vec3 normalRef, float thresh,
                inout vec3 avgNormal, inout float innerEdgePerc, inout float outerEdgePerc ){
  
  float innerEdge = 0.0;
  float outerEdge = 0.0;
  
  vec2 uvOffsetReach = txRes;
  
  vec2 curUVOffset;
  curUVOffset = uvOffsetReach * vec2( -1.0, -1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  curUVOffset = uvOffsetReach * vec2( -1.0, 0.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  curUVOffset = uvOffsetReach * vec2( -1.0, 1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  
  curUVOffset = uvOffsetReach * vec2( 0.0, -1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  curUVOffset = uvOffsetReach * vec2( 0.0, 1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  
  curUVOffset = uvOffsetReach * vec2( 1.0, -1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  curUVOffset = uvOffsetReach * vec2( 1.0, 0.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  curUVOffset = uvOffsetReach * vec2( 1.0, 1.0 );
  edgeLookUp( txColor,txDepth,txNormal, uv,curUVOffset,depthRef,normalRef,thresh,avgNormal, innerEdge,outerEdge );
  
  outerEdge *= step(0.05, outerEdge); 
  
  avgNormal = normalize(avgNormal);
  innerEdgePerc = innerEdge;
  outerEdgePerc = outerEdge;
}



// == == == == == == == == == == == == ==
// == MAIN VOID = == == == == == == == == ==
// == == == == == == == == == == == == == == ==

void main() {

// -- -- -- -- -- -- -- -- -- -- --
// -- Color, Depth, Normal,   -- -- --
// --   Shadow, & Glow Reads  -- -- -- --
// -- -- -- -- -- -- -- -- -- -- -- -- -- --
  vec2 uv = texcoord;
  vec2 uvShifted = abs(uv-.5);
  uvShifted *= uvShifted;
  
  vec4 baseCd = texture2D(colortex0, uv);
  vec4 outCd = baseCd;
  vec4 shadowPosDepthBase = texture2D(colortex1, uv); // Shadow Position and Depth
  vec3 posBase = shadowPosDepthBase.rgb;
  float depthBase = 1.0-shadowPosDepthBase.a;
  
  vec4 normalCd = texture2D(colortex2, uv);
  vec3 lightCd = texture2D(gaux1, uv).xyz;
  vec4 reflectionCd = texture2D(colortex9, uv*.3);
  //vec4 spectralDataCd = texture2D(colortex9, uv);


// -- -- -- -- -- -- -- --
// -- Glow Passes -- -- -- --
// -- -- -- -- -- -- -- -- -- --
  vec3 blurInitCd = texture2D(gaux2, uv*.4).rgb; // Bind 8
  vec3 blurFirstCd = texture2D(gaux3, uv*.3).rgb; // Bind 9
  vec3 blurSecondCd = texture2D(gaux4, uv*.3).rgb; // Bind 9
  
  
// -- -- -- -- -- -- -- --
// -- Depth Tweaks - -- -- --
// -- -- -- -- -- -- -- -- -- --
  float depth = 1.0-depthBase;//biasToOne(depthBase);
  //depth = min(1.0, depth*depth*min(1.0,1.5-depth));
  float depthCos = cos(depth*PI*.5);//*-.5+.5;
  
  
// -- -- -- -- -- 
// -- Shadows  -- --
// -- -- -- -- -- -- --
  //float shadow = lightCd.x;
  //float shadowDepth = lightCd.y;
  //shadowDepth = 1.0-(1.0-shadowDepth)*(1.0-shadowDepth);
  //shadowDepth *= shadowDepth;


// -- -- -- -- -- -- -- --
// -- Light Helpers  -- -- --
// -- -- -- -- -- -- -- -- -- --
  float lightLumaVal = lightCd.r;//luma(lightCd.rgb);



// -- -- -- -- -- -- -- --
// -- Depth Blur -- -- -- --
// -- -- -- -- -- -- -- -- -- --
  // All threads are in or out, leaving for now
  if( UnderWaterBlur && isEyeInWater > 0 ){
    float depthBlurInf = smoothstep( .5, 1.5, depth);//biasToOne(depthBase);
    
    float depthBlurTime = worldTime*.07 + depth*3.0;
    float depthBlurWarpMag = .006;
    float uvMult = 20.0 + 10.0*depthCos;
    
    vec2 depthBlurUV = uv + vec2( sin(uv.x*uvMult+depthBlurTime), cos(uv.y*uvMult+depthBlurTime) )*depthBlurWarpMag*depthBlurInf;
    vec2 depthBlurReach = vec2( max(0.0,depthBlurInf-length(blurInitCd.rgb)) * texelSize * 6.0 * (1.0-nightVision));
    vec4 depthBlurCd = boxSample( colortex0, depthBlurUV, depthBlurReach, .25 );
    depthBlurCd.rgb = mix( outCd.rgb*depthCos, (fogColor*.75+.25)*depthBlurCd.rgb, min(1.0, depth*10.0));
    
    float eyeWaterInf = (1.0-isEyeInWater*.25);
    float fogBlendDepth = ((depth+.5)*depth+.8);
    depthBlurCd.rgb = min(vec3(1.0), depthBlurCd.rgb*mix( (fogColor*fogBlendDepth), vec3(1.0), fogBlendDepth*eyeWaterInf));

    float fogDepth = 1.0-depth*depth;
    fogDepth = biasToOne(fogDepth);
	  fogDepth = clamp(1.0+log(pow(lightLumaVal,2.8+depth*0.50)), 0.0, 1.0)*(fogDepth*.85+.145)*lightLumaVal * min(1.0,isEyeInWater*.25);
    
    depthBlurCd = mix( outCd, depthBlurCd, fogDepth);
    baseCd = depthBlurCd;
    
  }
  

// -- -- -- -- -- -- -- -- -- -- -- -- --
// -- Light/Shadow Crepuscular Rays -- -- --
// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --

#ifdef OVERWORLD
  if(VolumeRayCount>0){
    vec2 volUv = uv;// * vec2(0.4);
    vec3 scenePosDepth = texture2D(colortex10, volUv ).rgb;
    outCd.rgb *= scenePosDepth.xyz;
  }
#endif

// -- -- -- -- -- -- --
// -- Reflection Map -- --
// -- -- -- -- -- -- -- -- --

  #if ReflectionQuality > 0
    outCd.rgb += reflectionCd.rgb * (lightCd.g*.5+.5) * min(1.0,depthCos*5.0)*.45;
  #endif


// -- -- -- -- --
// -- To Cam - -- --
// -- -- -- -- -- -- --
  // Fit Normal
  normalCd.rgb = normalCd.rgb*2.0-1.0;
  
  // Dot To Camera
  float dotToCam = dot(normalCd.rgb,normalize(vec3(.5-uv,1.0)));
  float dotToCamClamp = max(0.0, dotToCam);
  dotToCamClamp = smoothstep(.2,1.0, dotToCamClamp);


// -- -- -- -- -- -- -- 
// -- Sky Influence  -- --
// -- -- -- -- -- -- -- -- --
  float skyBrightnessMult=eyeBrightnessSmooth.y*0.004166666666666666;//  1.0/240.0
  float skyBrightnessInf = skyBrightnessMult*.5+.5;
  

// -- -- -- -- -- -- -- 
// -- Rain Influence  -- --
// -- -- -- -- -- -- -- -- --
  float rainInf = (1.0-rainStrength*.7);
  rainInf = mix( 1.0, rainInf, skyBrightnessMult);
  
  

// -- -- -- -- -- -- -- --
// -- Edge Detection -- -- --
// -- -- -- -- -- -- -- -- -- --
  float edgeDistanceThresh = .01;
  // Edge detect width shift, based on rain or being in water/lava/snow
  float reachOffset = min(.4,isEyeInWater*.5) + rainStrength*1.5;
  // Edge depth boost
  float edgeDepthInf = biasToOne( (depthCos*.8+.02)*(1.85-lightLumaVal*.5) );
  // Edge detect width
  float reachMult = mix(2.75-lightLumaVal*1.55, .6-skyBrightnessMult*.15+reachOffset, edgeDepthInf );//1.0;//depthBase*.5+.5 ;

  // Final Edge Value Multipliers
  float innerMult = 1.0;
  float outerMult = 1.0;

#ifdef NETHER
  // Tweak Nether settings 
  skyBrightnessInf = 1.0;
  // Make the edge lines fatter in the dark
	float invLighting = 1.0-(lightLumaVal*.4+.35);
  reachMult *= 1.1+invLighting;
  // Bias the Cosine Depth closer to the camera
  //depthCos=biasToOne(depthCos);
  depthCos=biasToOne(depthCos*(2.2*invLighting));
  
  innerMult = .95;
  outerMult = 1.35;
#endif
  
  vec3 avgNormal = normalCd.rgb;
  float innerEdgePerc = 0.0;
  float outerEdgePerc = 0.0;
  findEdges( colortex0, colortex1, colortex2,
             uv, res*(2.2)*reachMult*EdgeShading,
             depthBase, normalCd.rgb, edgeDistanceThresh, avgNormal,
             innerEdgePerc,outerEdgePerc );

  innerEdgePerc *= 1.0-min(1.0,float(max(0,isEyeInWater))*.35);
  innerEdgePerc *= dotToCamClamp*2.5-reachOffset*1.5;
  
  // Screen edges influence
  float screenEdgeMult = max(0.0, 1.0-maxComponent(uvShifted) * 2.5); // Higher the #, darker the edges
  
  float outerEdgeInf =  1.0 - max( 0.0, (edgeDepthInf-.825)*4.0 ); 

  // Output Individual Edge Values
  innerEdgePerc = clamp(innerEdgePerc * edgeDepthInf * screenEdgeMult * innerMult, 0.0, rainInf )  ;
  outerEdgePerc = clamp( outerEdgePerc * edgeDepthInf * outerMult, 0.0, rainInf * outerEdgeInf ) ;
	
  
  // Combine Inner & Outer Edge Values
  //float edgeInsideOutsidePerc = clamp(max(innerEdgePerc,outerEdgePerc)*(depthCos-.01)*10.5, 0.0, rainInf-float(isEyeInWater)*.27 );
  float edgeInsideOutsidePerc = clamp(max(innerEdgePerc,outerEdgePerc), 0.0, rainInf-float(isEyeInWater)*.27 );


// -- -- -- -- -- -- -- -- -- -- -- -- --
// -- World Specific Edge Colorization -- --
// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --
#ifdef OVERWORLD
  // Edge boost around well lit areas
  float sunEdgeInf = dot( sunVec, avgNormal );
  outCd.rgb += mix( outCd.rgb, fogColor, lightLumaVal*skyBrightnessMult)*edgeInsideOutsidePerc*lightLumaVal*.2*depthCos;
#elif defined NETHER
  //outCd.rgb *= outCd.rgb * vec3(.8,.6,.2) * edgeInsideOutsidePerc;// * (shadow*.3+.7);
	vec3 netherEdgeCd = mix( outCd.rgb*vec3(.75,.5,.2), mix(fogColor,outCd.rgb,depth), lightLumaVal*.85);
	
  outCd.rgb =  mix(outCd.rgb, netherEdgeCd, edgeInsideOutsidePerc);
#endif
  
  

// -- -- -- -- -- -- -- --
// -- Glow Mixing -- -- -- --
// -- -- -- -- -- -- -- -- -- --

  float lavaSnowFogInf = 1.0 - min(1.0, max(0.0,isEyeInWater-1.0)) ;
  
  //vec3 outGlowCd = max( blurSecondCd, max(blurInitCd, blurFirstCd) );
  vec3 outGlowCd =  blurSecondCd + blurInitCd ;//+ blurFirstCd;
  outCd.rgb += outGlowCd * GlowBrightness;// * lavaSnowFogInf;
  
  
  float edgeCdInf = step(depthBase, .9999);
  edgeCdInf *= lavaSnowFogInf;
  
  // Apply Edge Coloring
  outCd.rgb += outCd.rgb*.3*edgeInsideOutsidePerc*edgeCdInf;
  
  // Boost Glowing Entity's Color
  //float spectralInt = spectralDataCd.b;// + (spectralDataCd.g-.5)*3.0;
  //outCd.rgb += outCd.rgb * spectralInt * spectralDataCd.r;
  

// -- -- -- -- -- -- -- --
// -- World Color Modes -- -- --
// -- -- -- -- -- -- -- -- -- --


  // Matricies would be overkill for this...
  //   Sources: https://ixora.io/projects/colorblindness/color-blindness-simulation-research/
  //            https://www.inf.ufrgs.br/~oliveira/pubs_files/CVD_Simulation/CVD_Simulation.html
  // Data gathering and assistance from Claude Sonnet

  #if ( BaseQuality == 2 ) // High Quality Mode

    #if ( WorldColor == 1 ) // Protanopia (red-blind)
        // Transformation matrix for protanopia simulation
        mat3 protanopia = mat3(
            0.567, 0.433, 0.0,
            0.558, 0.442, 0.0,
            0.0,   0.242, 0.758
        );
        outCd.rgb = protanopia * baseCd.rgb;
    #elif ( WorldColor == 2 ) // Deuteranopia (green-blind)
        // Transformation matrix for deuteranopia simulation
        mat3 deuteranopia = mat3(
            0.625, 0.375, 0.0,
            0.7,   0.3,   0.0,
            0.0,   0.3,   0.7
        );
        outCd.rgb = deuteranopia * baseCd.rgb;
    #elif ( WorldColor == 3 ) // Tritanopia (blue-blind)
        // Transformation matrix for tritanopia simulation
        mat3 tritanopia = mat3(
            0.95,  0.05,  0.0,
            0.0,   0.433, 0.567,
            0.0,   0.475, 0.525
        );
        outCd.rgb = tritanopia * baseCd.rgb; 
    #elif ( WorldColor == 4 ) // Greyscale
        outCd.rgb = vec3( luma(baseCd.rgb) );
    #endif
    
  #else // Everything Else Mode, Low - Mid
    
    // Precomputed `mix()` values from transformation matrices
    #if ( WorldColor == 1 ) // Protanopia (red-blind)
      // Derived from matrix: outR = 0.567*R + 0.433*G; outG = 0.558*R + 0.442*G; outB = 0.758*B + 0.242*G
      outCd.r = mix( baseCd.r, baseCd.g, 0.433 ) * 1.2; // Boost purely to keep brightness; Magic Numbers are bad, but ... look dev
      outCd.g = mix( baseCd.r, baseCd.g, 0.442 ) * 1.2; // Boost purely to keep brightness
      outCd.b = mix( baseCd.b, baseCd.g, 0.242 ) * 0.9 ; // Boost purely to keep brightness
    #elif ( WorldColor == 2 ) // Deuteranopia (green-blind)
      // Derived from matrix: outR = 0.625*R + 0.375*G; outG = 0.7*R + 0.3*G; outB = 0.7*B + 0.3*G
      outCd.r = mix( baseCd.r, baseCd.g, 0.375 ) * 1.5 ; // Same dip as above
      outCd.g = mix( baseCd.r, baseCd.g, 0.3 ) * 1.1;
      outCd.b = mix( baseCd.b, baseCd.g, 0.3 ) * 0.8 ;
    #elif ( WorldColor == 3 ) // Tritanopia (blue-blind)
      // Derived from matrix: outR = 0.95*R + 0.05*G; outG = 0.433*G + 0.567*B; outB = 0.525*B + 0.475*G
      outCd.r = mix( baseCd.r, baseCd.g, 0.05 ); // Same dip as above
      outCd.g = mix( baseCd.g, baseCd.b, 0.567 ) * 0.9 ;
      outCd.b = mix( baseCd.b, baseCd.g, 0.475 );
    #elif ( WorldColor == 4 ) // Greyscale
      outCd.rgb = vec3( luma(baseCd.rgb) );
    #endif

    // If curious about the magic-number boost values --
    //   Matrix multiplication rotates the vector around the color space,
    //     Keeping magnitude / brightness the same vector length.
    //   Using a Mix is like taking a linear blend between two colors,
    //     Try linearly blending two vectors / matrices together and see what happens-
    //       Volume collapse
    //         The difference between Lerp & Slerp
    //   So you are losing magnitude in certain areas of the blended color,
    //     The boost magic numbers are set by-eye to help things look better,
    //       Look dev

  #endif
    

// -- -- -- -- -- -- -- -- -- --
// -- Debugging Visualization -- --
// -- -- -- -- -- -- -- -- -- -- -- --

// Shadow Helper Mini Window
//   hmmmmm picture-in-picture
//     drooollllssss
//

// Debug - Render Buffers; Depth, Block Lighting, Normal, Glow, Shadow Volume
#if ( DebugView == DEBUG_RenderBuffers )

	vec2 debugShadowUV = vec2(uv.x*1.225, uv.y)*3.4;

	// -- -- -- -- -- -- -- -- -- -- -- -- --
  // -- Left Side of Screen, Top Down - -- --
	// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --

	vec2 debugBufferCdUV = debugShadowUV + vec2(-0.1,-2.3);
	vec2 debugBufferTexUV = debugBufferCdUV;
	vec3 bufferCd = texture2D(gaux1, debugBufferTexUV ).rrr;
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	float shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

	// -- -- --

	debugBufferCdUV = debugShadowUV + vec2(-0.1,-1.2);
	debugBufferTexUV = debugBufferCdUV;
	bufferCd = vec3( 1.0-texture2D(colortex1, debugBufferTexUV ).a );
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

	// -- -- --

	debugBufferCdUV = debugShadowUV + vec2(-0.1,-0.1);
	debugBufferTexUV = debugBufferCdUV;
	bufferCd = texture2D(colortex2, debugBufferTexUV ).rgb;
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

	// -- -- -- -- -- -- -- -- -- -- -- -- --
  // -- Right Side of Screen, Top Down - -- --
	// -- -- -- -- -- -- -- -- -- -- -- -- -- -- --

	debugBufferCdUV = debugShadowUV + vec2(-3.05,-2.3);
	debugBufferTexUV = debugBufferCdUV;
	bufferCd = texture2D(gaux2, debugBufferTexUV * .4 ).rgb;
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

	// -- -- --

	debugBufferCdUV = debugShadowUV + vec2(-3.05,-1.2);
	debugBufferTexUV = debugBufferCdUV;
  #if ReflectionQuality > 0
    bufferCd = texture2D(colortex9, debugBufferTexUV * .3 ).rgb;
  #else
    bufferCd = texture2D(gaux3, debugBufferTexUV * .3 ).rgb;
  #endif
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

	// -- -- --

	debugBufferCdUV = debugShadowUV + vec2(-3.05,-0.1);
	debugBufferTexUV = debugBufferCdUV;
  
  #ifdef OVERWORLD
	  bufferCd = texture2D(colortex10, debugBufferTexUV  ).rgb;
  #else
	  bufferCd = texture2D(gaux4, debugBufferTexUV * .4 ).rgb;
  #endif
	debugBufferCdUV = abs(debugBufferCdUV-.5);
	shadowHelperMix = max(debugBufferCdUV.y,debugBufferCdUV.x);
	bufferCd = mix( vec3(0.0), bufferCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, bufferCd, step(shadowHelperMix, 0.502));

  float uvEdges = max( max( max( step(1.0, debugBufferTexUV.x), step(1.0, debugBufferTexUV.y) ), step(debugBufferTexUV.x, 0.0) ), step(debugBufferTexUV.y, 0.0) );
  //outCd.rgb = mix( vec3(0.0,1.0,0.0), vec3(1.0,0.0,0.0), uvEdges );


#elif ( DebugView == DEBUG_ShadowCam )
	//float fitWidth = 1.0 + fract(viewWidth/float(shadowMapResolution))*.5;
	float fitWidth = 1.0 + aspectRatio*.45;
	vec2 debugShadowUV = vec2( 1.0-uv.y, (uv.x-.5)*fitWidth+.5)*2.35;
	
	vec2 debugShadowCdUV = debugShadowUV + vec2(-0.1,-2.15);
	vec2 debugShadowTexUV = 1.0-debugShadowCdUV;
	debugShadowTexUV.x = mix( debugShadowCdUV.x, 1.0-debugShadowCdUV.x, dayNight );
	vec3 shadowCd = texture2D(shadowcolor0, debugShadowTexUV ).rgb;
	debugShadowCdUV = abs(debugShadowCdUV-.5);
	float shadowHelperMix = max(debugShadowCdUV.y,debugShadowCdUV.x);
	shadowCd = mix( vec3(0.0), shadowCd, step(shadowHelperMix, 0.50));

	// -- 
	outCd.rgb = mix( outCd.rgb, shadowCd, step(shadowHelperMix, 0.502));

	// -- -- --

	debugShadowCdUV = debugShadowUV + vec2(-1.2,-2.15);
	debugShadowTexUV = 1.0-debugShadowCdUV;
	debugShadowTexUV.x = mix( debugShadowCdUV.x, 1.0-debugShadowCdUV.x, dayNight );
	vec4 shadowData = texture2D(shadowcolor1, debugShadowTexUV );
	shadowCd = texture2D(shadowcolor0, debugShadowTexUV ).rgb;
	shadowData.g = mix( 1.0, shadowData.g, step(0.0,shadowData.g));
	shadowCd = mix( shadowData.ggg, shadowCd, step(0.5, shadowData.r));
	debugShadowCdUV = abs(debugShadowCdUV-.5);
	shadowHelperMix = max(debugShadowCdUV.y,debugShadowCdUV.x);
	shadowData.rgb = mix( vec3(0.0), shadowCd, step(shadowHelperMix, 0.50));
	// -- 
	outCd.rgb = mix( outCd.rgb, shadowData.rgb, step(shadowHelperMix, 0.502));

	// -- -- --
	
// Debug - Shadow Debug
//   Adding the mini cam cause its fun
#elif ( DebugView == DEBUG_ShadowDebug )
	//float fitWidth = 1.0 + fract(viewWidth/float(shadowMapResolution))*.5;
	float fitWidth = 1.0 + aspectRatio*.45;
	vec2 debugShadowUV = vec2( 1.0-uv.y, ((uv.x)-.5)*fitWidth+.5)*2.35 + vec2(-1.2,-2.15);
	//debugShadowUV.x = mix( debugShadowUV.x, 1.0-debugShadowUV.x, step( 0.0, sunVec.z));
	vec3 shadowCd = texture2D(shadowcolor0, debugShadowUV ).xyz;
	debugShadowUV = abs(debugShadowUV-.5);
	float shadowHelperMix = max(debugShadowUV.y,debugShadowUV.x);
	shadowCd = mix( vec3(0.0), shadowCd.rgb, step(shadowHelperMix, 0.50));
	
	//shadowCd=vec3(abs(sunVec.x));
	outCd.rgb = mix( outCd.rgb, shadowCd, step(shadowHelperMix, 0.502));


// Debug - Vanilla -vs- procPromo Debugger
#elif ( DebugView == DEBUG_CompareVanilla )
	float debugBlender = step( .5, uv.x);
	outCd = mix( baseCd, outCd, debugBlender);
#endif

//outCd.rgb = vec3( step(.99999, edgeDepthInf));
//outCd.rgb = vec3( biasToOne(edgeDepthInf) );

// -- -- -- -- -- -- -- -- -- -- -- -- -- --
 
  //outCd.rgb = texture2D(colortex9, uv ).rgb;
  //outCd.rgb = blurSecondCd.rgb;
  //outCd.rgb = blurInitCd.rgb;
  //outCd.rgb = blurFirstCd.rgb;
  
  //outCd.rgb = texture2D(gaux2, uv*.4).rgb; // Bind 8
  //outCd.rgb = texture2D(gaux3, uv*.3).rgb; // Bind 9
  //outCd.rgb = baseCd.rgb; // Bind 9
	gl_FragData[0] = vec4(outCd.rgb,1.0);
}
#endif