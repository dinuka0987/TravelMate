// Public sample coordinates only; no credentials or user data are required.
(async () => {
  const url = new URL('https://api.open-meteo.com/v1/forecast');
  url.search = new URLSearchParams({latitude:'6.8667',longitude:'81.0466',current:'temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m',temperature_unit:'celsius',wind_speed_unit:'kmh',timezone:'auto',timeformat:'unixtime'});
  const response = await fetch(url,{signal:AbortSignal.timeout(18000)});
  if(!response.ok) throw Error(`Weather API returned HTTP ${response.status}.`);
  const data = await response.json();
  if(!Number.isFinite(data.current?.temperature_2m)||!Number.isFinite(data.current?.time)||!Number.isFinite(data.current?.weather_code)||data.current_units?.temperature_2m!=='°C'||data.current_units?.wind_speed_10m!=='km/h')throw Error('Weather response validation failed.');
  console.log(`Live weather check passed for Ella: ${data.current.temperature_2m}°C, WMO ${data.current.weather_code}, valid at ${new Date(data.current.time*1000).toISOString()}.`);
})().catch(error=>{console.error(error.message);process.exitCode=1;});
