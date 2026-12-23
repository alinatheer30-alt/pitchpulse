// Kick-off weather from Open-Meteo (free, no key). Forecasts exist only ~16 days ahead, so
// older or far-future matches return null rather than a guess.
import { cache } from './cache.js';
import { config } from './config.js';

const WMO = {
  0: 'Clear', 1: 'Mainly clear', 2: 'Partly cloudy', 3: 'Overcast', 45: 'Fog', 48: 'Fog',
  51: 'Light drizzle', 53: 'Drizzle', 55: 'Heavy drizzle', 61: 'Light rain', 63: 'Rain', 65: 'Heavy rain',
  71: 'Light snow', 73: 'Snow', 75: 'Heavy snow', 80: 'Showers', 81: 'Showers', 82: 'Heavy showers',
  95: 'Thunderstorm', 96: 'Thunderstorm', 99: 'Thunderstorm',
};

export async function kickoffWeather(city, kickoffISO, now = new Date()) {
  if (!city) return null;
  const kickoff = new Date(kickoffISO);
  const days = (kickoff - now) / 86400_000;
  if (days > 15 || days < -1) return null;
  return cache.wrap(`wx:${city}:${kickoffISO.slice(0, 13)}`, config.ttl.weather, async () => {
    const geo = await (await fetch(`https://geocoding-api.open-meteo.com/v1/search?count=1&name=${encodeURIComponent(city.split(',')[0])}`, { signal: AbortSignal.timeout(6000) })).json();
    const place = geo.results?.[0];
    if (!place) return null;
    const day = kickoffISO.slice(0, 10);
    const u = `https://api.open-meteo.com/v1/forecast?latitude=${place.latitude}&longitude=${place.longitude}&hourly=temperature_2m,weather_code,precipitation_probability,wind_speed_10m&timezone=UTC&start_date=${day}&end_date=${day}`;
    const wx = await (await fetch(u, { signal: AbortSignal.timeout(6000) })).json();
    const hour = kickoff.toISOString().slice(0, 13) + ':00';
    const i = wx.hourly?.time?.indexOf(hour) ?? -1;
    if (i < 0) return null;
    return {
      source: 'Open-Meteo forecast',
      place: `${place.name}, ${place.country}`,
      temperatureC: wx.hourly.temperature_2m[i],
      condition: WMO[wx.hourly.weather_code[i]] ?? 'Unknown',
      code: wx.hourly.weather_code[i],
      precipitationChance: wx.hourly.precipitation_probability?.[i] ?? null,
      windKph: wx.hourly.wind_speed_10m?.[i] ?? null,
    };
  });
}
