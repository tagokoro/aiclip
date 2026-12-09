const http = require("http");
const { total } = require("./cart");

const port = process.env.PORT || 3000;

http
  .createServer((req, res) => {
    if (req.url === "/health") return res.end("ok");
    res.end(JSON.stringify({ total: total([{ price: 100, qty: 2 }]) }));
  })
  .listen(port, () => console.log(`listening on ${port}`));
