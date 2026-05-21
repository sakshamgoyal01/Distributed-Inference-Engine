import {
  registerWorker
} from "iii-sdk";

const ENGINE_URL =
  "ws://10.0.1.122:49134";

console.log(
  "================================"
);

console.log(
  "Starting caller worker"
);

console.log(
  "Connecting to engine:",
  ENGINE_URL
);

console.log(
  "================================"
);

async function main() {

  const worker: any =
    await registerWorker(
      ENGINE_URL,
      {
        workerId:
          "caller-worker"
      }
    );

  console.log(
    "Connected to engine"
  );

  // ====================================
  // RPC FUNCTION
  // ====================================

  worker.registerFunction(
    "caller::chat_completion",
    async (payload: any) => {

      try {

        console.log(
          "================================"
        );

        console.log(
          "Incoming request payload"
        );

        console.log(
          JSON.stringify(payload)
        );

        console.log(
          "Calling inference worker..."
        );

        const result =
          await worker.trigger({
            function_id:
              "inference::run_inference",
            payload
          });

        console.log(
          "Inference result:"
        );

        console.log(
          JSON.stringify(result)
        );

        // ====================================
        // VERY IMPORTANT
        // iii HTTP RESPONSE FORMAT
        // ====================================

        return {

          status_code: 200,

          headers: {
            "Content-Type":
              "application/json"
          },

          body: {

            response:
              result?.response ||
              "No response returned"

          }
        };

      } catch (err: any) {

        console.error(
          "Caller worker error:"
        );

        console.error(err);

        return {

          status_code: 500,

          headers: {
            "Content-Type":
              "application/json"
          },

          body: {
            error:
              String(err)
          }
        };
      }
    }
  );

  console.log(
    "Registered caller::chat_completion"
  );

  // ====================================
  // HTTP TRIGGER
  // ====================================

  await worker.registerTrigger({
    type: "http",
    function_id:
      "caller::chat_completion",
    config: {
      api_path:
        "/v1/chat/completions",
      http_method:
        "POST"
    }
  });

  console.log(
    "Registered HTTP trigger"
  );

  // ====================================
  // HEARTBEAT
  // ====================================

  setInterval(() => {

    console.log(
      "Caller worker heartbeat"
    );

  }, 30000);
}

main().catch((err) => {

  console.error(
    "Fatal caller worker error:"
  );

  console.error(err);

  process.exit(1);
});