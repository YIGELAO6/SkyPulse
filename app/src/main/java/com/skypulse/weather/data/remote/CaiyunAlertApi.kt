package com.skypulse.weather.data.remote

import com.skypulse.weather.model.CaiyunAlertResponse
import retrofit2.http.GET
import retrofit2.http.Query

/**
 * 彩云天气独立预警 API。
 * 使用独立 Retrofit 实例，base URL 由 BuildConfig.ALERT_BASE_URL 注入
 */
interface CaiyunAlertApi {

    @GET("v3/alert/location")
    suspend fun getAlerts(
        @Query("latitude") latitude: Double,
        @Query("longitude") longitude: Double
    ): CaiyunAlertResponse
}
