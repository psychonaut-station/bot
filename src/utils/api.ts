import { request } from "undici";

import config from "@/configuration";

type Response<T> =
    | { statusCode: 200; body: T }
    | { statusCode: 404; body: undefined }
    | { statusCode: 409; body: undefined };

export async function get<T>(endpoint: string) {
    const response = await request(`${config.api.url}/${endpoint}`, {
        headers: {
            "X-API-KEY": config.api.token,
        },
    });

    if (response.statusCode === 500) {
        throw new Error("Internal server error");
    }

    let body: unknown;

    if (response.headers["content-type"] === "application/json") {
        body = await response.body.json();
    }

    return {
        statusCode: response.statusCode,
        body: body as T,
    } as Response<T>;
}

export async function post<T>(endpoint: string, body?: any) {
    const response = await request(`${config.api.url}/${endpoint}`, {
        method: "POST",
        headers: {
            "X-API-KEY": config.api.token,
            "Content-Type": "application/json",
        },
        body: body ? JSON.stringify(body) : null,
    });

    if (response.statusCode === 500) {
        throw new Error("Internal server error");
    }

    let body_: unknown;

    if (response.headers["content-type"] === "application/json") {
        body_ = await response.body.json();
    }

    return {
        statusCode: response.statusCode,
        body: body_ as T,
    } as Response<T>;
}
