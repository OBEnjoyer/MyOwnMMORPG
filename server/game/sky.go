package game

import "time"

const (
	WorldID         = "bellwater_1"
	WorldName       = "Bellwater 1"
	daySeconds      = 24 * 60
	forecastSeconds = 3 * 60
)

type Sky struct {
	ID               string  `json:"id"`
	Name             string  `json:"name"`
	Day              int64   `json:"day"`
	Minute           float64 `json:"minute"`
	DaySeconds       int     `json:"day_seconds"`
	Weather          string  `json:"weather"`
	WeatherUntilTick uint64  `json:"weather_until_tick"`
}

// Each real second advances one game minute. A wall-clock anchor lets the
// sky continue when nobody is connected and through server restarts.
// Forecast changes rotate through the hours instead of fixing rain to dusk.
func skyAt(now time.Time, tick uint64) Sky {
	forecast := [...]string{"clear", "cloudy", "clear", "mist", "clear", "cloudy", "rain", "mist", "clear", "rain", "cloudy"}
	const dayMS = daySeconds * 1000
	const periodMS = forecastSeconds * 1000
	ms := max(int64(0), now.UnixMilli())
	remaining := periodMS - ms%periodMS
	stepMS := Step.Milliseconds()
	return Sky{
		ID: WorldID, Name: WorldName, Day: ms/dayMS + 1, Minute: float64(ms%dayMS) / 1000,
		DaySeconds: daySeconds, Weather: forecast[ms/periodMS%int64(len(forecast))],
		WeatherUntilTick: tick + uint64((remaining+stepMS-1)/stepMS),
	}
}
