// GBuffer - Entities GLSL
// Written by Kevin Edzenga, ProcStack; 2022-2023
//

#ifdef VSH


#define gbuffers_entities

#include "/shaders.settings"
#include "utils/shadowCommon.glsl"

uniform float frameTimeCounter;
uniform mat3 normalMatrix;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjectionInverse;
uniform vec3 sunPosition;

uniform int blockEntityId;
uniform int entityId;

uniform int currentRenderedItemId;

uniform sampler2D gcolor;

uniform float viewWidth;
uniform float viewHeight;

attribute vec4 mc_Entity;
attribute vec4 mc_midTexCoord;
attribute vec4 at_tangent;                      //xyz = tangent vector, w = handedness, added in 1.7.10

varying vec2 texelSize;
varying vec2 texcoordmid;
varying vec4 texcoord;
varying vec4 vtexcoordam;
varying vec4 color;
varying vec4 lmcoord;

varying vec4 vPos;
varying vec3 vLocalPos;
varying vec3 vNormal;
varying vec3 vWorldNormal;
varying float vNormalSunDot;
varying vec3 vAvgColor;
varying float vAvgColorBlend;


#ifdef OVERWORLD
	// Sun Moon Influence
	uniform mat4 shadowModelView;
	uniform mat4 shadowProjection;

	uniform float dayNight;
  uniform float moonPhaseMultEntities;
  uniform float sunMoonShadowInf;
  uniform float sunAngle;
  uniform float eyeBrightnessFit;
	uniform vec3 shadowLightPosition;

	
  varying float vNormalSunInf;
	varying float sunPhaseMult;
	varying float moonShadowToggle;
	varying vec4 shadowPos;
  varying float vShadowValid;
  varying float vShadowPush;
#endif

const float EPSILON = 0.0001;


void main() {

  vec4 position = gl_ModelViewMatrix * gl_Vertex;
	vLocalPos = position.xyz;
  
  vPos = gl_ProjectionMatrix * position;
  gl_Position = vPos;
  
  vPos = gl_ModelViewMatrix * gl_Vertex;

  vNormal = normalize(gl_NormalMatrix * gl_Normal);
  vWorldNormal = gl_Normal;

  color = gl_Color;
  //color.a=1.0;


  texelSize = vec2(1.0/64.0, 1.0/32.0);//vec2(1.0/viewWidth,1.0/viewWidth);
  texcoord = gl_TextureMatrix[0] * gl_MultiTexCoord0;

  lmcoord = gl_TextureMatrix[1] * gl_MultiTexCoord1;

  gl_FogFragCoord = gl_Position.z;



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
	//dayNightMult = 0.0;
	sunPhaseMult = 1.0;
	
	// Sun Influence
	sunPhaseMult = step(sunAngle, .5);//1.0-max(0.0,sunAngle*2.0-1.0);
  
	//sunPhaseMult = 1.0-(sunPhaseMult*sunPhaseMult*sunPhaseMult);
	
	// Moon Influence
	moonShadowToggle = sunMoonShadowInf * step(0.5, sunAngle);

	//dayNightMult = mix( 1.0, moonPhaseMultEntities, (1.0-sunPhaseMult) * eyeBrightnessFit );
  

  // Block Tinting
  //   Specifically the Pale Garden biome
  //     I'd like to expand this to more biomes later
  //       Like Lush Caves with a hint of green would be delightful
  //float greyInf = (skyColor.b-skyColor.r) / skyColor.b;
  //vBiomeColorInf =  min( 1.0, (min(1.0,greyInf*5.0) * .8 + .2) + rainStrength );

	
#endif


  //vec2 midcoord = (gl_TextureMatrix[0] *  mc_midTexCoord).st;
  vec2 midcoord = (gl_TextureMatrix[0] *  vec4(mc_midTexCoord.st,0.0,1.0)).st;
  texcoordmid=midcoord;
  vec2 texcoordminusmid = texcoord.xy-midcoord;
  vtexcoordam.pq = abs(texcoordminusmid)*2.0;
  vtexcoordam.st = min(texcoord.xy ,midcoord-texcoordminusmid);
  
  
  vNormal = normalize(gl_NormalMatrix * gl_Normal);
  
  //vec3 localSunPos = (gbufferProjectionInverse * gbufferModelViewInverse * vec4(sunPosition,1.0) ).xyz;
  vec3 localSunPos = (gbufferProjectionInverse * gbufferModelViewInverse * vec4(sunPosition,1.0) ).xyz;
  
  
  float avgBlend = .5;
  
  ivec2 txlOffset = ivec2(2);
  vec3 mixColor;
  vec4 tmpCd;
  float avgDiv = 0.0;
  tmpCd = color*texture2D(gcolor, midcoord);
    mixColor = tmpCd.rgb;
    avgDiv += tmpCd.a;
  tmpCd = color*textureOffset(gcolor, midcoord, ivec2(txlOffset.x, txlOffset.y) );
    mixColor = mix( mixColor, tmpCd.rgb, avgBlend*tmpCd.a);
    avgDiv += tmpCd.a;
  tmpCd = color*textureOffset(gcolor, midcoord, ivec2(txlOffset.x, -txlOffset.y) );
    mixColor = mix( mixColor, tmpCd.rgb, avgBlend*tmpCd.a);
    avgDiv += tmpCd.a;
  tmpCd = color*textureOffset(gcolor, midcoord, ivec2(-txlOffset.x, -txlOffset.y) );
    mixColor = mix( mixColor, tmpCd.rgb, avgBlend*tmpCd.a);
    avgDiv += tmpCd.a;
  tmpCd = color*textureOffset(gcolor, midcoord, ivec2(-txlOffset.x, txlOffset.y) );
    mixColor = mix( mixColor, tmpCd.rgb, avgBlend*tmpCd.a);
    avgDiv += tmpCd.a;
  
  vAvgColor = mixColor;
  
  // 
  vAvgColorBlend = 0.0;
  if(mc_Entity.x == 603){
    vAvgColorBlend = 0.5;
  }

  // Maps
  if(entityId == 604){
    vAvgColorBlend = 1.0;
  }

  //vAvgColorBlend = float( currentRenderedItemId  );
  
}
#endif

#ifdef FSH


/* RENDERTARGETS: 0,1,2,7,6 */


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
uniform sampler2D normals;
uniform int fogMode;
uniform vec3 sunPosition;
uniform vec4 spriteBounds; 
uniform vec4 entityColor;
uniform vec3 fogColor;
uniform float sunMoonCrossFade;
uniform float moonPhaseMultTerrain;
uniform float moonInf;

uniform int blockEntityId;
uniform int entityId;


varying vec4 color;
varying vec4 texcoord;
varying vec4 lmcoord;

varying vec2 texelSize;
varying vec2 texcoordmid;
varying vec4 vtexcoordam;

varying vec4 vPos;
varying vec3 vNormal;
varying vec3 vWorldNormal;
varying float vNormalSunDot;
varying vec3 vAvgColor;
varying float vAvgColorBlend;


#ifdef OVERWORLD
	// Sun Moon Influence
	uniform sampler2DShadow shadowtex0;
	uniform sampler2D shadowcolor0;
	uniform sampler2D shadowcolor1;
	uniform float rainStrength;
	uniform float sunMoonShadowInf;
	uniform vec3 shadowLightPosition;
	uniform float eyeBrightnessFit;
	uniform float dayNight;
	
	varying vec3 vLocalPos;
  varying float vNormalSunInf;
	varying float sunPhaseMult;
	varying float moonShadowToggle;
	varying vec4 shadowPos;
  varying float vShadowValid;
  varying float vShadowPush;
#endif

const int GL_LINEAR = 9729;
const int GL_EXP = 2048;



void main() {

  vec2 tuv = texcoord.st;
  vec4 baseCd = texture2D(gcolor, tuv);
  vec4 txCd = baseCd;
  float avgDelta = 0.0;
  //vec2 screenSpace = (gl_FragCoord.xy/gl_FragCoord.z);
  //screenSpace = (screenSpace*texelSize)-.5;

  if( baseCd.a < 0.0001 ){
    discard;
  }

  if( DetailBlurring > 0.0 ){
    //diffuseSampleXYZFetch( gcolor, tuv, texcoordmid, texelSize*1.0, 0.0, DetailBlurring, baseCd, txCd, avgDelta);
    diffuseSampleXYZ( gcolor, tuv, vtexcoordam, texelSize*2.0, 0.0, DetailBlurring, baseCd, txCd, avgDelta);
    //txCd = diffuseNoLimit( gcolor, tuv, vec2(0.10) );
	}else{
		txCd = texture(gcolor, tuv);
	}

  txCd = mix( txCd, baseCd, vAvgColorBlend );

  vec2 luv = lmcoord.st;
  vec4 lightBaseCd = texture2D(lightmap, luv);
  vec3 lightCd = lightBaseCd.rgb*.9+.15;
  float lightLuma = luma(lightCd);
  float lightShadowBlend = clamp( (lightBaseCd.r-.4)*2., 0.0, 1.0 );
  lightShadowBlend = biasToOne( lightShadowBlend );
  
  vec4 outCd = txCd * color;
  baseCd *= color;
  
  float avgColorBlender = max(0.0, dot(outCd.rgb,(txCd.rgb)));
  float cdComp=1.0-abs(min(1.0,maxComponent(baseCd.rgb)*1.0)-.5)*2.0;
  avgColorBlender = clamp( (avgColorBlender-.85)*1.75+.25, 0.0, 1.0 )*cdComp;
  //avgColorBlender = min(1.0, avgColorBlender-(baseCd.r*baseCd.g*baseCd.b)*2.0);
  outCd.rgb =  mix( baseCd.rgb, outCd.rgb, avgColorBlender );
  
  float highlights = dot(normalize(sunPosition),vNormal);
  highlights = (highlights-.5)*0.3;

  float outEffectGlow = 0.0;
  
  

  float depth = min(0.999999, gl_FragCoord.w);
	float depthBias = biasToOne(depth, 10.5);
	float depthFog = min(1.0, depth*2.5 );


	float lightLumaBase = lightCd.r;// biasToOne( lightCd.r );



  // -- -- -- -- -- -- -- --


  // -- -- -- -- -- -- -- --
  // Based on shadow lookup from Chocapic13's HighPerformance Toaster
  //   Update : It's been 4 years, it's not even close anymore
  //              But respect to Chocapic13!  Thanks for the knowledge!
  //                I'm still using your unchanged Diagonal3 hehe
  //
	float skyBrightness = 1.0;
  float shadowDist = 0.0;
  float diffuseSun = 1.0;
  float shadowAvg = 1.0;
  vec4 shadowCd = vec4(0.0);
  float reachMult = 0.0;
  
  float toCamNormalDot = dot(normalize(-vPos.xyz*vec3(1.3,1.35,1.3)),vNormal)+.2;
  float surfaceShading = 9.0-abs(toCamNormalDot);

  float fogColorBlend = 1.0;
	
	float ambBrightness = 3.0;
  float shadowSurfaceInfOut = 1.0;
  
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
  
  ambBrightness = 1.0;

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


	float fogLuma = luma(fogColor);
	outCd.rgb = mix( outCd.rgb*(max(vec3(fogColor*ambBrightness), fogColor.rgb)*.5+.5), outCd.rgb, depthFog );


// -- -- -- -- -- 
// -- Haize -- -- --
// -- -- -- -- -- -- --
#ifdef OVERWORLD
  float haizeBlender = clamp((1.0-(depthBias+.25)*1.25), 0.0, 1.0);
  haizeBlender *= haizeBlender*(haizeBlender*.5+.5);
  outCd.rgb = mix(outCd.rgb, fogColor, haizeBlender);
#endif

// -- -- -- -- --
// -- Debug -- -- --
// -- -- -- -- -- -- --

  #if ( DebugView == DEBUG_CompareVanilla )
    float debugBlender = step( .0, vPos.x );
    outCd = mix( baseCd, outCd, debugBlender);
  #endif
	
  float entityCd = maxComponent(entityColor.rgb);
  outCd.rgb = mix( outCd.rgb, entityColor.rgb, entityCd*.95);  

  //outCd.rgb = vec3(lightLumaShifted);
  
  gl_FragData[0] = outCd;
  //gl_FragData[1] = vec4(1.0-depth, outEffectGlow, 0.0, 1.0);
  gl_FragData[1] = vec4(outShadowPos, 1.0-outDepth);
  gl_FragData[2] = vec4(vNormal.xyz*.5+.5,shadowSurfaceInfOut);
  gl_FragData[2] = vec4(vWorldNormal.xyz*.5+.5,shadowSurfaceInfOut);
  gl_FragData[3] = vec4( lightLuma, 0.0, 0.0,1.0);
  gl_FragData[4] = vec4(vec3(0.0),1.0);

}
#endif
