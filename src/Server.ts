// import * as crypto from 'crypto';
// // @ts-ignore
// global.crypto = crypto;

import { Boom } from "@hapi/boom";
import makeWASocket, {
  DisconnectReason,
  fetchLatestBaileysVersion,
  makeCacheableSignalKeyStore,
  proto,
  useMultiFileAuthState,
  WAMessageContent,
  WAMessageKey,
} from "@whiskeysockets/baileys";
import MAIN_LOGGER from "@whiskeysockets/baileys/lib/Utils/logger";
import NodeCache from "node-cache";
import qrcode from "qrcode-terminal";
import express from "express";
import Queue from "bull";
import { Job } from "bull";
import { createBullBoard } from "@bull-board/api";
import { BullAdapter } from "@bull-board/api/bullAdapter";
import { ExpressAdapter } from "@bull-board/express";

const logger = MAIN_LOGGER.child({});
logger.level = "info";

// external map to store retry counts of messages when decryption/encryption fails
// keep this out of the socket itself, so as to prevent a message decryption/encryption loop across socket restarts
const msgRetryCounterCache = new NodeCache();

// Store removed for stability
// const store = makeInMemoryStore({ logger });
// store?.readFromFile("./baileys_store_multi.json");
// setInterval(() => {
//   store?.writeToFile("./baileys_store_multi.json");
// }, 10_000);

let activeSock: ReturnType<typeof makeWASocket> | undefined;

// start a connection
const startSock = async () => {
  const { state, saveCreds } = await useMultiFileAuthState("baileys_auth_info");
  // fetch latest version of WA Web
  const { version, isLatest } = await fetchLatestBaileysVersion();
  console.log(`using WA v${version.join(".")}, isLatest: ${isLatest}`);

  const sock = makeWASocket({
    version,
    logger,
    printQRInTerminal: true,
    auth: {
      creds: state.creds,
      /** caching makes the store faster to send/receive messages */
      keys: makeCacheableSignalKeyStore(state.keys, logger),
    },
    msgRetryCounterCache,
    generateHighQualityLinkPreview: true,
    // ignore all broadcast messages -- to receive the same
    // comment the line below out
    // shouldIgnoreJid: jid => isJidBroadcast(jid),
    // implement to handle retries & poll updates
    getMessage,
  });

  // store?.bind(sock.ev);
  activeSock = sock;

  sock.ev.on('connection.update', (update) => {
    const { connection, lastDisconnect, qr } = update
    if (qr) {
      qrcode.generate(qr, { small: true });
    }
    if (connection === 'close') {
      const shouldReconnect = (lastDisconnect.error as Boom)?.output?.statusCode !== DisconnectReason.loggedOut
      console.log('connection closed due to ', lastDisconnect.error, ', reconnecting ', shouldReconnect)
      // reconnect if not logged out
      if (shouldReconnect) {
        startSock()
      }
    } else if (connection === 'open') {
      console.log('opened connection')
    }
  })

  sock.ev.on("creds.update", async () => {
    await saveCreds();
  })

  // history received
  sock.ev.on("messaging-history.set", async ({ chats, contacts, messages, isLatest }) => {
    console.log(
      `recv ${chats.length} chats, ${contacts.length} contacts, ${messages.length} msgs (is latest: ${isLatest})`
    );
  })

  // received a new message
  sock.ev.on("messages.upsert", async (upsert) => {
    console.log("recv messages ", JSON.stringify(upsert, undefined, 2));

    if (upsert.type === "notify") {
      for (const msg of upsert.messages) {
        // Ignore group messages to avoid processing & replying in groups
        const jid = msg.key?.remoteJid;
        if (jid && jid.endsWith('@g.us')) {
          console.log('ignored group:', jid)
          continue;
        }
        try {
          const { default: ServiceLayer } = await import(
            "./ServiceLayer.js"
          );
          ServiceLayer.readMessage(sock, msg);
          delete require.cache[require.resolve("./ServiceLayer.js")];
        } catch (e) {
          console.log(e);
        }
      }
    }
  })

  return sock;
};

async function getMessage(
  key: WAMessageKey
): Promise<WAMessageContent | undefined> {
  // if (store) {
  //   const msg = await store.loadMessage(key.remoteJid!, key.id!);
  //   return msg?.message || undefined;
  // }

  // only if store is present
  return proto.Message.fromObject({});
}

startSock();

// --- BULL QUEUE SETUP ---
interface MessageJobData {
  jid: string;
  body: string;
  sender: string;
  numero: string;
}

const redisConfig = {
  host: process.env.REDIS_HOST || 'localhost',
  port: Number(process.env.REDIS_PORT) || 6379,
};

const messageQueue = new Queue<MessageJobData>('WhatsApp messages', {
  redis: redisConfig,
  defaultJobOptions: {
    removeOnComplete: 100,
    removeOnFail: 50,
    attempts: 3,
    backoff: {
      type: 'exponential',
      delay: 2000,
    },
  },
});

// Worker para processar mensagens
messageQueue.process('send-message', 80, async (job: Job<MessageJobData>) => {
  const { jid, body, sender } = job.data;

  if (!activeSock) {
    throw new Error('WhatsApp socket não inicializado');
  }

  job.progress(25);

  try {
    await activeSock.sendMessage(jid, { text: body });
    job.progress(100);

    console.log(`✅ Mensagem enviada para ${jid} de ${sender}`);
    return { success: true, sentAt: new Date().toISOString() };
  } catch (error: any) {
    console.error(`❌ Erro ao enviar para ${jid}:`, error.message);
    throw new Error(`WhatsApp error: ${error.message}`);
  }
});

// Event listeners da fila
messageQueue.on('completed', (job: Job, result) => {
  console.log(`Job ${job.id} completed:`, result);
});

messageQueue.on('failed', (job: Job, err) => {
  console.log(`Job ${job.id} failed:`, err.message);
});

messageQueue.on('stalled', (job: Job) => {
  console.log(`Job ${job.id} stalled`);
});

// --- BULL BOARD DASHBOARD ---
const serverAdapter = new ExpressAdapter();
serverAdapter.setBasePath('/admin/queues');

const { addQueue } = createBullBoard({
  queues: [new BullAdapter(messageQueue)],
  serverAdapter: serverAdapter,
});

// --- REST API ---
const app = express();
app.use(express.json());

// Dashboard route
app.use('/admin/queues', serverAdapter.getRouter());

app.post('/send', async (req, res) => {
  try {
    const { numero, nome, mensagem } = req.body || {};
    if (!numero || !nome || !mensagem) {
      return res.status(400).json({ error: 'Campos obrigatórios: numero, nome, mensagem' });
    }

    const jid = `${String(numero).replace(/\D/g, '')}@s.whatsapp.net`;
    const body = `${nome}: ${mensagem}`;

    // Adiciona job na fila em vez de enviar diretamente
    const job = await messageQueue.add('send-message', {
      jid,
      body,
      sender: nome,
      numero: String(numero)
    }, {
      priority: 1,
      delay: 0
    });

    const waiting = await messageQueue.getWaiting();
    const active = await messageQueue.getActive();

    return res.json({
      ok: true,
      jobId: job.id,
      queueStatus: {
        waiting: waiting.length,
        active: active.length,
        position: waiting.length + 1
      }
    });
  } catch (e: any) {
    console.log('REST /send error:', e?.message || e);
    return res.status(500).json({ error: 'Falha ao adicionar na fila' });
  }
});

// Endpoint para status da fila
app.get('/queue/status', async (req, res) => {
  try {
    const [waiting, active, completed, failed] = await Promise.all([
      messageQueue.getWaiting(),
      messageQueue.getActive(),
      messageQueue.getCompleted(),
      messageQueue.getFailed()
    ]);

    return res.json({
      queue: {
        waiting: waiting.length,
        active: active.length,
        completed: completed.length,
        failed: failed.length
      }
    });
  } catch (e: any) {
    return res.status(500).json({ error: 'Erro ao consultar fila' });
  }
});

const PORT = Number(process.env.PORT || 3000);
app.listen(PORT, () => {
  console.log(`REST API escutando em http://0.0.0.0:${PORT}`);
});
