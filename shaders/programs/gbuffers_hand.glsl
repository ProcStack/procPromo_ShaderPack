// GBuffer - Hands GLSL
// Written by Kevin Edzenga, ProcStack; 2022-2023
//

#ifdef VSH

#define gbuffers_hand

#include "/shaders.settings"
#include "utils/shadowCommon.glsl"

uniform float frameTimeCounter;
uniform mat3 normalMatrix;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjectionInverse;

uniform int heldItemId;
uniform int heldItemId2;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;

uniform int blockEntityId;
uniform int entityId;

uniform vec3 sunPosition;

uniform float viewWidth;
uniform float viewHeight;

attribute vec4 mc_Entity;
attribute vec4 mc_midTexCoord;

varying vec2 texelSize;
varying vec4 texcoord;
varying vec4 color;
varying vec4 lmcoord;
varying vec2 texmidcoord;

varying vec4 vtexcoordam; // .st for add, .pq for mul
varying vec2 vtexcoord;
varying float vTexColorOnly;


varying float vWhichHandItem; // 0 = left; 1 = right
varying float vLeftGlowPerc;
varying float vRightGlowPerc;
varying float vGlowPerc;

varying vec4 vPos;
varying vec3 vNormal;

#ifdef OVERWORLD

	uniform mat4 shadowModelView;
	uniform mat4 shadowProjection;
	uniform vec3 shadowLightPosition;
  uniform float sunMoonShadowInf;
  uniform float sunAngle;

  varying float vNormalSunDot;

	// Sun Moon Influence
  varying float vNormalSunInf;
	varying vec4 shadowPos;
	varying float sunPhaseMult;
  varying float vShadowValid;
  varying float vShadowPush;
	varying float moonShadowToggle;
#endif

const float EPSILON = 0.0001;


void main() {


  vec4 position = gl_ModelViewMatrix * gl_Vertex;
  float center = position.x;

  float isWhichHand = step( 0.0, center ); // Right to init
  float isLeftHand = step( 0.0, center );
  float isRightHand = step( center, 0.0 ); 
  float leftGlow = (heldBlockLightValue2/15.);//*isLeftHand;
  float rightGlow = (heldBlockLightValue/15.);//*isRightHand;

  //float posScalarDir = heldItemId==111 ? -1.0 : 1.0;
  float posScalarDir = -1.0;// -(step( -0.0, center )*2.0-1.0);
  

// Move hands inward and angle toward camera
//   Needed for filming usable vertical content...
//     Either I hide it or leave it on a branch...
#if HandPosScalar < 1.0

  float handAngle = 0.5; // radians; .35 = ~20 degrees
  float sideRotation = -handAngle * posScalarDir * (1.0-HandPosScalar);
  float rotationCos = cos(sideRotation);
  float rotationSin = sin(sideRotation);

  mat3 yRotation = mat3(
    rotationCos, 0.0, -rotationSin,
    0.0,         1.0,  0.0,
    rotationSin, 0.0,  rotationCos
  );

  // Move hand "near" center, rotate, move back to original position
  float handScalarComp = (1.0-HandPosScalar)*posScalarDir;
  vPos = vec4( yRotation * vec3(gl_Vertex.x+handScalarComp, gl_Vertex.yz), gl_Vertex.w );
  vPos.x -= handScalarComp*0.75;
  vPos.z -= handScalarComp*handScalarComp*handScalarComp*posScalarDir*.5; // Depth


#else
  vPos =  gl_Vertex;
#endif

  position = gl_ModelViewMatrix * vPos;



#ifdef OVERWORLD
  
  vNormalSunDot = dot(normalize(shadowLightPosition), vNormal);
  
	float posLen = length(position);
  vNormalSunInf = step( EPSILON, vNormalSunDot)*max(0.0, 1.0-posLen * Normal_InfFalloffRate );
  
  // Shadow Prep --
	// Invert vert  modelVert positions 
  float depth = min(1.5, length(position.xyz)*.015 );
  vec3 shadowPosition = mat3(gbufferModelViewInverse) * position.xyz + gbufferModelViewInverse[3].xyz;
  //float shadowPushAmmount =  (depth*.2 + .00030 ) ;
  float shadowPushAmmount =  ( .0000001 ) ;
	
  vec3 shadowNormal = normalMatrix*gl_Normal;//mat3(shadowProjection) * mat3(shadowModelView) * gl_Normal;//vaNormal;
	float sNormRef = max(abs(shadowNormal.x), abs(shadowNormal.y) );
	
	// `+ (0.75-depth*.55)` is scalping fixes
	//sNormRef = max( -shadowNormal.y*depth, sNormRef + (0.75+depth*.15	) );
	sNormRef = max( -shadowNormal.y*depth, sNormRef );
  shadowPushAmmount *= sNormRef;
  vec3 shadowPush = shadowNormal*shadowPushAmmount ;
  
  shadowPos.xyz = mat3(shadowModelView) * (shadowPosition.xyz+shadowPush) + shadowModelView[3].xyz;
  vec3 shadowProjDiag = diagonal3(shadowProjection);
  shadowPos.xyz = (shadowProjDiag * shadowPos.xyz + shadowProjection[3].xyz);
  shadowPos.w = 1.0;

  // Match shadow.glsl: warp per vertex before rasterization and interpolation.
  shadowPos = distortShadowShift(shadowPos);
  vShadowValid=step(abs(shadowPos.x),1.0)*step(abs(shadowPos.y),1.0);
  vShadowPush = 1.0-abs(gl_Normal.y);//step( 0.000001, shadowNormal.y );

  #if ( DebugView == DEBUG_ShadowDebug ) // Debug Vision : Shadow Debug
		// Verts push out on the left side of the screen
    //   Showing how far its sampling for the shadow base value
    position.xyz = mat3(gbufferModelView) * (shadowPosition.xyz+shadowPush*clamp(1.0-position.x,0.0,1.0)) + gbufferModelView[3].xyz;
  #endif

	// Sun Moon Influence
	sunPhaseMult = 1.0;
	
	// Sun Influence
	sunPhaseMult = step(sunAngle, .5);//1.0-max(0.0,sunAngle*2.0-1.0);

	// Moon Influence
	moonShadowToggle = sunMoonShadowInf * step(0.5, sunAngle);


#endif



  gl_Position = gl_ProjectionMatrix * position;


  // -- -- --
  
  color = gl_Color;


  texelSize = vec2(1.0/viewWidth,1.0/viewHeight);
  texcoord = gl_TextureMatrix[0] * gl_MultiTexCoord0;

  lmcoord = gl_TextureMatrix[1] * gl_MultiTexCoord1;

  gl_FogFragCoord = gl_Position.z;


  
  vec2 midcoord = (gl_TextureMatrix[0] *  mc_midTexCoord).st;
  vec2 texcoordminusmid = texcoord.xy-midcoord;
  texmidcoord = midcoord;
  vtexcoordam.pq = abs(texcoordminusmid)*2.0;
  vtexcoordam.st = min(texcoord.xy ,midcoord-texcoordminusmid);
  vtexcoord = sign(texcoordminusmid)*0.5+0.5;
  
  
  vNormal = normalize((gl_NormalMatrix * gl_Normal));
  


  //vec3 localSunPos = (gbufferProjectionInverse * gbufferModelViewInverse * vec4(sunPosition,1.0) ).xyz;
  vec3 localSunPos = (gbufferProjectionInverse * gbufferModelViewInverse * vec4(sunPosition,1.0) ).xyz;
           

  float curGlowPerc=0.0;
  if( heldItemId == 14 ){
    curGlowPerc = 1. ;
  }
  if( heldItemId == 15  ){
    curGlowPerc = .95 ;
  }
  if( heldItemId == 16  ){
    curGlowPerc = .35 ;
  }
  if( heldItemId == 17  ){
    curGlowPerc = 3.5 ;
  }
  vRightGlowPerc = rightGlow*curGlowPerc;
  
  curGlowPerc=0.0;
  if( heldItemId2 == 14 ){
    curGlowPerc = 1. ;
    isWhichHand=1.0-isWhichHand;
  }
  if( heldItemId2 == 15 ){
    curGlowPerc = .95 ;
    isWhichHand=1.0-isWhichHand;
  }
  if( heldItemId2 == 16 ){
    curGlowPerc = .35 ;
    isWhichHand=1.0-isWhichHand;
  }
  if( heldItemId2 == 17 ){
    curGlowPerc = 3.5 ;
    isWhichHand=1.0-isWhichHand;
  }
  vLeftGlowPerc = leftGlow*curGlowPerc;
  vGlowPerc = max( vLeftGlowPerc, vRightGlowPerc );
  vWhichHandItem = isWhichHand;
  
  
  // Items that shouldn't have additional effects
  vTexColorOnly = float( mc_Entity.x == 605  );
  vTexColorOnly = float( entityId );
  vTexColorOnly = float( blockEntityId );
}
#endif

#ifdef FSH
/* RENDERTARGETS: 0,1,2,7,6 */

#define gbuffers_hand

/* --
const int gcolorFormat = RGBA8;
const int gdepthFormat = RGBA16; //it's to inacurrate otherwise
const int gnormalFormat = RGB10_A2;
 -- */

#include "/shaders.settings"
#include "utils/shadowCommon.glsl"
#include "utils/mathFuncs.glsl"
#include "utils/texSamplers.glsl"

uniform sampler2D gcolor;
uniform sampler2D lightmap;
uniform sampler2DShadow shadow;
uniform sampler2D normals;
uniform vec3 fogColor;
uniform int fogMode;
uniform int isEyeInWater; 
uniform vec3 sunPosition;
uniform float sunMoonCrossFade;
uniform float moonPhaseMultTerrain;
uniform float moonInf;

varying vec4 color;
varying vec4 texcoord;
varying vec4 lmcoord;

varying vec2 texelSize;
varying vec2 texmidcoord;
varying vec4 vtexcoordam; // .st for add, .pq for mul
varying vec2 vtexcoord;

varying float vWhichHandItem; // 0 = left; 1 = right
varying float vLeftGlowPerc;
varying float vRightGlowPerc;
varying float vGlowPerc;
varying float vBlurPerc;

varying float vTexColorOnly;

varying vec4 vPos;
varying vec3 vNormal; 

#ifdef OVERWORLD
	uniform sampler2DShadow shadowtex0;
	uniform sampler2D shadowcolor0;
	uniform sampler2D shadowcolor1;
	uniform float rainStrength;
	uniform vec3 shadowLightPosition;
	uniform float eyeBrightnessFit;


	// Sun Moon Influence
	varying float sunPhaseMult;
	varying vec4 shadowPos;
  varying float vShadowValid;
  varying float vShadowPush;
	varying float moonShadowToggle;
#endif

const int GL_LINEAR = 9729;
const int GL_EXP = 2048;




void main() {

  vec2 tuv = texcoord.st;
  
  
  
  //vec4 txCd = diffuseSampleNoLimit( gcolor, tuv, texelSize );
  //vec4 txCd = diffuseNoLimit( gcolor, tuv, texelSize );
  vec4 txCd = diffuseNoLimit( gcolor, tuv, vec2(0.001) );
  float glowInf = 0.0;
  
  vec2 luv = lmcoord.st;
  vec4 lightBaseCd = texture2D(lightmap, luv);
  
  vec4 outCd = txCd * lightBaseCd * color;
  
  float depth = min(0.999999, gl_FragCoord.w);
	float depthBias = biasToOne(depth, 10.5);




	float skyBrightness = 1.0;
  float shadowDist = 0.0;
  float diffuseSun = 1.0;
  float shadowAvg = 1.0;
  vec4 shadowCd = vec4(0.0);
  float reachMult = 0.0;
  
  float toCamNormalDot = dot(normalize(-vPos.xyz*vec3(1.3,1.35,1.3)),vNormal)+.2;
  float surfaceShading = 9.0-abs(toCamNormalDot);

  float shadowSurfaceInfOut = 1.0;
  
  vec3 lightCd = lightBaseCd.rgb*.9+.15;
	float lightLumaBase = lightCd.r;
  float lightLuma = luma(lightCd);
  float lightShadowBlend = clamp( (lightBaseCd.r-.4)*2., 0.0, 1.0 );
  lightShadowBlend = biasToOne( lightShadowBlend );

  float outDepth = min(0.99999, gl_FragCoord.w);

    // -- -- -- -- -- -- -- -- -- -- -- --
    // -- Shadow Sampling & Influence - -- --
    // -- -- -- -- -- -- -- -- -- -- -- -- -- --
vec3 outShadowPos = vPos.xyz;
#ifdef OVERWORLD

  skyBrightness = eyeBrightnessFit;
  float skyBrightnessMult = eyeBrightnessFit;
  float rainStrengthVal = rainStrength;
  float rainStrengthInv = 1.0-rainStrengthVal;

  float lightLumaShifted = shiftBlackLevels( lightLumaBase ); // lightCd.r;
  

  vec3 shadowData = vec3(0.0);
  float shadowBase = 1.0;
  float shadowDepthInf = 1.0;

  float shadowInfFit = 0.025;
  float shadowInfFitInv = 40.0; // 1.0/shadowInfFit;

  // Shadow brightness of surfaces facing camera
  float shadowSurfaceInf = clamp( (shadowInfFit-(-dot(normalize(shadowLightPosition), vNormal)))
														*shadowInfFitInv*1.5, 0.0, 1.0 );
  float shadowValid = vShadowValid*sunMoonCrossFade;

#if ShadowSampleCount > 0

  vec3 localShadowOffset = shadowPosOffset;
  localShadowOffset.z = 0.5 - min( 1.0, (shadowThreshBase + shadowThreshDist) * shadowThreshold );
  //localShadowOffset.z = 0.5 - min( 1.0, (shadowThreshBase + shadowThreshDist) * shadowThreshold + (1.0-depthBias)*.002 );
  
  vec4 shadowPosLocal = shadowPos;
  
// Implement --	
//  vWorldNormal.y*(1.0-shadowData.b)

  vec3 baseShadowLookup = shadowPosLocal.xyz * shadowPosMult + localShadowOffset;

  localShadowOffset.z = 0.5 - min( 1.0, ( 0.00002) * shadowThreshold );
  outShadowPos = shadowPosLocal.xyz * shadowPosMult + localShadowOffset;

  vec3 projectedShadowPosition = baseShadowLookup;
  //float shadowFade = clamp( (1.0-max(abs(shadowPosLocal.x),abs(shadowPosLocal.y))) * shadowEdgeFade, 0.0, 1.0) ;
  #if VolumeRayCount == 0
    // Get base shadow value
      shadowBase = texture(shadowtex0, baseShadowLookup);
      //float waterShadowBase = texture(shadowtex1, projectedShadowPosition + localShadowOffset);
      
    // Get base shadow source block color
      //shadowCd=texture(shadowcolor0, baseShadowLookup.xy); 
      
    // Get shadow source distance
    // Delta of frag shadow distance * shadowDistBiasMult
      //shadowData = texture(shadowcolor1, baseShadowLookup.xy).rgg;
      //shadowData.b = max(0.0, shadowData.g - length(shadowPosLocal.xyz) ) * shadowDistBiasMult;
      
      // //shadowCd.rgb = mix( vec3(1.0), shadowCd.rgb, shadowFade ); 
      //shadowCd.rgb = mix( vec3(1.0), shadowCd.rgb, shadowData.r*shadowFade ); 

    // Higher the value, the softer the shadow
    //   ...well "softer", distance of multi-sample
      //reachMult = min(10.0,  shadowData.b*1.2 + 2.2 );

      reachMult = max(0.0, reachMult - (min(1.0,outDepth*1000.0)*.5))*1.2 ;
      reachMult = 1.0+outDepth*0.75 ;

      // Delay shadowAvg to let shadowBase return
      shadowAvg = shadowBase ;

    // Shadow Multisampling based on quality level
    #if ShadowSampleCount == 2
      vec2 posOffset;

      for( int x=0; x<axisSamplesCount; ++x){
        posOffset = axisSamples[x]*reachMult*shadowMapTexelSize;
        //projectedShadowPosition = vec3(shadowPosLocal.xy+posOffset,shadowPosLocal.z)
        //															* shadowPosMult + localShadowOffset;
        //projectedShadowPosition = baseShadowLookup + vec3( posOffset, -0.002-0.003*depthBias );
        projectedShadowPosition = baseShadowLookup + vec3( posOffset, 0.000 );
      
        //shadowAvg = mix( shadowAvg, texture(shadowtex0, projectedShadowPosition), axisSamplesFit);
        shadowAvg += texture(shadowtex0, projectedShadowPosition);
      }
      shadowAvg = shadowAvg * axisSamplesFitInc;
      //shadowAvg = biasToOne(shadowAvg, 2.0);
    #elif ShadowSampleCount >= 3
      vec2 posOffset;

      for( int x=0; x<boxSamplesCount; ++x){
        posOffset = boxSamples[x]*reachMult*shadowMapTexelSize;
        
        projectedShadowPosition = baseShadowLookup + vec3( posOffset, 0.0 );
        //shadowAvg = mix( shadowAvg, texture(shadowtex0, projectedShadowPosition), boxSampleFit);
        shadowAvg += texture(shadowtex0, projectedShadowPosition);
      }
      shadowAvg = shadowAvg * boxSampleFitInc;
      //shadowAvg = biasToOne(shadowAvg, 2.0);
    #endif
  #endif

  // -- -- --

  shadowDepthInf = clamp( (depth*Distance_DarkenMult), 0.0, 1.0 );
  shadowDepthInf *= shadowDepthInf;

// Verts not facing the sun should never have non-1.0 shadow values
	////shadowCd.rgb = mix( vec3(1.0), shadowCd.rgb, min(1.0,vNormalSunInf*shadowDepthInf));
	//shadowCd.rgb = mix( vec3(1.0), shadowCd.rgb*vNormalSunInf, vNormalSunInf);

// Distance Rolloff
  shadowAvg = clamp(shadowAvg + min(1.0, length(baseShadowLookup.xy) * 0.00375), 0.0, 1.0);
  //shadowAvg = shadowData.b;
  shadowAvg = min( 1.0, shadowAvg*1.5 ); // Shimmer exists still, just snuff out the noise
  

  #if VolumeRayCount > 0
    shadowSurfaceInfOut = shadowSurfaceInf;
    shadowSurfaceInf = 1.0;
  #endif
  
// -- -- --

	//shadowRainStrength *= shadowData.b;
  float nightLightInfluence = (1.0-lightLumaBase);
  nightLightInfluence = clamp( nightLightInfluence*nightLightInfluence * 6.0, 0.1,1.0);
  nightLightInfluence = mix( 1.0, nightLightInfluence, moonShadowToggle );


// -- -- --

//  Distance influence of surface shading --
  shadowAvg = mix( mix(1.0,(shadowAvg*shadowSurfaceInf),shadowValid), min(shadowAvg,shadowSurfaceInf), shadowAvg*shadowValid)
                    * skyBrightness * rainStrengthInv * nightLightInfluence;
                    //* skyBrightness * rainStrengthInv * moonPhaseMultTerrain * nightLightInfluence;
  shadowAvg = mix( 0.0,mix( shadowAvg, shadowAvg*moonPhaseMultTerrain, moonInf), eyeBrightnessFit);


  // -- -- --
	
  diffuseSun *= mix( max(0.0,shadowDepthInf-rainStrengthVal), shadowAvg, sunMoonCrossFade  ) * nightLightInfluence ;

#elif VolumeRayCount == 0
  // For -Off- Shadow & Ambiance Volume
  float nightLightInfluence = (1.0-lightLumaBase);
  nightLightInfluence = clamp( nightLightInfluence*nightLightInfluence * 6.0, 0.1,1.0);
  nightLightInfluence = mix( 1.0, nightLightInfluence, moonShadowToggle );

  shadowAvg = mix( shadowAvg, shadowSurfaceInf, shadowValid*eyeBrightnessFit )
                * lightLuma * skyBrightness * rainStrengthInv * nightLightInfluence;
  diffuseSun *= shadowAvg;

#elif VolumeRayCount > 0
  // For -Off- Shadow & -On- Ambiance Volume
  shadowSurfaceInfOut = shadowSurfaceInf;
#endif


  // -- -- -- -- -- -- -- --
  // -- Lighting & Diffuse - --
  // -- -- -- -- -- -- -- -- -- --
    
  // Mute Shadows during Rain
  diffuseSun = mix( diffuseSun, 0.50, rainStrength);
  
  //  lightCd = mix(  lightCd, mix( lightCd * diffuseSun, lightCd, lightShadowBlend ), eyeBrightnessFit );
  //lightCd = lightCd * diffuseSun;

  // -- Check -
  //lightCd =  max( lightCd, lightCd * (diffuseSun*.5*eyeBrightnessFit+.5*(1.0-eyeBrightnessFit))) ;


  // Mix translucent color
	/*
  lightCd = mix( lightCd, shadowCd.rgb,
									clamp(shadowData.r*(1.0-shadowBase)
									//* max(0.0,shadowDepthInf*2.0-1.0)
									- shadowData.b*2.0, 0.0, 1.0) );
  */
  
  outCd.rgb *= mix(max( (min(vec3(1.0),shadowAvg+lightCd*shadowLightInf)), shiftBlackLevels(luma(lightCd))*shadowMaxSaturation), vec3(1.0),shadowAvg)*min(1.0,lightLumaShifted);
  //outCd.rgb *= mix(max( (min(vec3(1.0),shadowAvg+diffuseSun*shadowLightInf)), shiftBlackLevels(lightLuma)*shadowMaxSaturation), vec3(1.0),shadowAvg);
	
  // Shadow influenced by depth using rain
  float lightDepthRainMixer = mix( depthBias*depthBias, (depthBias*.5+.5), rainStrengthInv );
	outCd.rgb *=  mix( vec3(1.0),  vec3(min(  1.0,lightShadowBlend*lightDepthRainMixer+moonPhaseMultTerrain)), (1.0-sunPhaseMult)  );


#else
  // Nether and End
  outCd.rgb *= lightBaseCd.rgb*.6+(outCd.rgb*.4+.2);
#endif
// Shadow End





  
  surfaceShading = 1.0-abs(dot(normalize(-vPos.xyz*vec3(1.0,.91,1.0)),vNormal.xyz));
  surfaceShading *= dot(normalize(sunPosition),vNormal.xyz)*.2;
  surfaceShading *= max(0.0,dot( normalize(sunPosition), vec3(0.0,0.0,-1.0)));
  outCd.rgb += vec3( surfaceShading*.2 );
  


    // TODO : Update isEyeInWater to not be ifs
    float distMix = min(1.0,gl_FragCoord.w);
    vec3 fogCg = vec3(fogColor.rbg)*.2+.7;
    if( isEyeInWater == 1 ){ // Water
      outCd.rgb *= mix( outCd.rgb, outCd.rgb*mix(fogColor, vec3(1,1,1),distMix*.7+.3), (1.0-distMix) );
    }else if( isEyeInWater == 2 ){ // Lava
      outCd.rgb *= fogCg;//mix( outCd.rgb, fogColor, (1.0-distMix) );
    //}else if( isEyeInWater == 3 ){ // Snow
    //  outCd.rgb *= fogCg;
    }

  //vec3 cdDeltas = vec3( outCd.r-max(outCd.g,outCd.b), outCd.g-max(outCd.r,outCd.b), outCd.b-max(outCd.r,outCd.g) );
  float cdDeltaSub = .9;
  vec3 cdDeltas = vec3( outCd.r-max(outCd.g,outCd.b)*cdDeltaSub, outCd.g-max(outCd.r,outCd.b)*cdDeltaSub, outCd.b-max(outCd.r,outCd.g)*cdDeltaSub );
  float glowMult = max(length(outCd.rgb)*.4, max( cdDeltas.r, max(cdDeltas.g, cdDeltas.b))*2.0);
  


  if( vTexColorOnly > .5 ){
    outCd = txCd * lightBaseCd * color;
  }


  vec3 glowHSV = rgb2hsv(outCd.rgb);
  glowHSV.z *= glowInf*glowInf*.7;//glowVal;

  #if ( DebugView == DEBUG_CompareVanilla )
    vec4 baseCd = texture2D( gcolor, tuv );
    float debugBlender = step( .0, vPos.x);
    outCd = mix( outCd, baseCd, debugBlender);
  #endif
  


  gl_FragData[0] = outCd;
  //gl_FragData[1] = vec4(vec3( min(1.0,gl_FragCoord.w)-.0001 ), 1.0);
  gl_FragData[1] = vec4(outShadowPos.xyz, 0.9);
  gl_FragData[2] = vec4(vNormal.xyz*.5+.5,1.0);
  //gl_FragData[3] = vec4(1.0,min(.999999,gl_FragCoord.w)+.5,0.0,1.0);//glowVal);
  gl_FragData[3] = vec4(outDepth+.5,0.0,0.0,1.0);//glowVal);
  gl_FragData[4] = vec4(glowHSV,1.0);//glowVal);

  /*
    gl_FragData[0].rgb = mix(gl_FragData[0].rgb, gl_Fog.color.rgb, clamp((gl_FogFragCoord - gl_Fog.start) * gl_Fog.scale, 0.0, 1.0));
  */
}

#endif
