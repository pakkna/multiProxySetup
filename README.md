২. প্রক্সি VPS সার্ভারে (Ubuntu 24.04) ডাউনলোড করে রান করুন

উপায় ক — শুধু স্ক্রিপ্টটি ডাউনলোড করে চালানো (সবচেয়ে দ্রুত):

Public repo হলে:
bash
curl -fsSL https://raw.githubusercontent.com/pakkna/sniper/optimize/multi-ip-squid-setup.sh -o multi-ip-squid-setup.sh
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh


উপায় খ — git clone করে চালানো:

bash
git clone -b optimize https://github.com/pakkna/sniper.git /tmp/sniper-proxy
cd /tmp/sniper-proxy
chmod +x multi-ip-squid-setup.sh
sudo ./multi-ip-squid-setup.sh
