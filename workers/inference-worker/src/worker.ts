import {
  registerWorker
} from "iii-sdk";

import {
  pipeline
} from "@xenova/transformers";

const ENGINE_URL =
  "ws://10.0.1.122:49134";

console.log(
  "================================"
);

console.log(
  "Starting inference worker"
);

console.log(
  "Connecting to engine:",
  ENGINE_URL
);

console.log(
  "================================"
);

console.log(
  "Loading model..."
);

const generator =
  await pipeline(
    "text-generation",
    "Xenova/distilgpt2"
  );

console.log(
  "Model loaded successfully"
);

const worker: any =
  await registerWorker(
    ENGINE_URL,
    {
      workerId:
        "inference-worker"
    }
  );

console.log(
  "Connected to engine"
);

worker.registerFunction(
  "inference::run_inference",
  async (payload: any) => {

    try {

      console.log(
        "================================"
      );

      console.log(
        "Inference request received"
      );

      console.log(
        "Payload:",
        JSON.stringify(payload)
      );

      console.log(
        "================================"
      );

      const messages =
        payload?.body?.messages ||
        payload?.messages ||
        [];

      if (
        !Array.isArray(messages) ||
        messages.length === 0
      ) {

        return {
          response:
            "No messages provided"
        };
      }

      const prompt =
        messages
          .map(
            (m: any) =>
              `${m.role}: ${m.content}`
          )
          .join("\n");

      console.log(
        "Generated prompt:"
      );

      console.log(prompt);

      if (!prompt.trim()) {

        return {
          response:
            "Prompt was empty"
        };
      }

      const result: any =
        await generator(
          prompt,
          {
            max_new_tokens: 50,
            temperature: 0.7
          }
        );

      console.log(
        "Raw model result:"
      );

      console.log(
        JSON.stringify(result)
      );

      const generatedText =
        result?.[0]?.generated_text ||
        "No response generated";

      console.log(
        "Generated text:"
      );

      console.log(generatedText);

      return {
        response:
          String(generatedText)
      };

    } catch (err: any) {

      console.error(
        "Inference error:"
      );

      console.error(err);

      return {
        response:
          "Inference failed",
        error:
          String(err)
      };
    }
  }
);

console.log(
  "Registered inference::run_inference"
);

setInterval(() => {

  console.log(
    "Inference heartbeat"
  );

}, 30000);